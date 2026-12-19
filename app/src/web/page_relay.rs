//! The notebook lives in the browser, so the MCP server (mcp.rs) asks the page for its cells.
//! The page waits on /api/assistant_wait for a request, and answers it on /api/assistant_answer.
//! Only one page listens: the last one that got the focus. Browsers open few connections per
//! site, and a waiting request in every tab would use them all.

use std::collections::{BTreeMap, VecDeque};
use std::sync::mpsc::{channel, RecvTimeoutError, Sender};
use std::sync::{Condvar, Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};

use serde_json::{json, Value as Json};

/// Then the page asks again.
const LONGEST_WAIT: Duration = Duration::from_secs(25);
/// Between two waits, a page is away for a moment.
const LONGEST_ABSENCE: Duration = Duration::from_secs(8);
pub const LONGEST_ANSWER: Duration = Duration::from_secs(60);

#[derive(Debug, PartialEq)]
pub enum AskError {
    NoPage,
    PageLeft,
    TimedOut,
}

#[derive(Default)]
pub struct PageRelay {
    state: Mutex<RelayState>,
    changed: Condvar,
}

#[derive(Default)]
struct RelayState {
    listening_page: Option<String>,
    waiting_count: usize,
    last_seen: Option<Instant>,
    last_id: u64,
    requests: VecDeque<Json>,
    askers: BTreeMap<u64, Sender<Json>>,
}

impl RelayState {
    fn has_page(&self) -> bool {
        let is_recent = self.last_seen.is_some_and(|seen| seen.elapsed() < LONGEST_ABSENCE);
        self.listening_page.is_some() && (self.waiting_count > 0 || is_recent)
    }

    /// Dropping the askers tells them that nobody will answer.
    fn forget_requests(&mut self) {
        self.requests.clear();
        self.askers.clear();
    }
}

impl PageRelay {
    fn lock_state(&self) -> MutexGuard<'_, RelayState> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// With `takes_over`, this page replaces the one that listens.
    pub fn wait_for_request(&self, page: &str, takes_over: bool) -> Json {
        let mut state = self.lock_state();
        if takes_over || state.listening_page.is_none() {
            state.listening_page = Some(page.to_string());
            self.changed.notify_all();
        }
        let deadline = Instant::now() + LONGEST_WAIT;
        state.waiting_count += 1;
        let reply = loop {
            if state.listening_page.as_deref() != Some(page) {
                break json!({ "isReplaced": true });
            }
            if let Some(request) = state.requests.pop_front() {
                break json!({ "request": request });
            }
            let left = deadline.saturating_duration_since(Instant::now());
            if left.is_zero() {
                break json!({});
            }
            let woken = self.changed.wait_timeout(state, left);
            state = woken.unwrap_or_else(PoisonError::into_inner).0;
        };
        state.waiting_count -= 1;
        state.last_seen = Some(Instant::now());
        reply
    }

    pub fn receive_answer(&self, id: u64, answer: Json) {
        if let Some(asker) = self.lock_state().askers.remove(&id) {
            // The asker may have given up already.
            let _ = asker.send(answer);
        }
    }

    pub fn forget_page(&self, page: &str) {
        let mut state = self.lock_state();
        if state.listening_page.as_deref() == Some(page) {
            state.listening_page = None;
            state.forget_requests();
            self.changed.notify_all();
        }
    }

    pub fn ask_page(&self, action: &str, arguments: &Json) -> Result<Json, AskError> {
        self.ask_page_within(action, arguments, LONGEST_ANSWER)
    }

    fn ask_page_within(
        &self,
        action: &str,
        arguments: &Json,
        longest: Duration,
    ) -> Result<Json, AskError> {
        let (asker, answer) = channel();
        let id = {
            let mut state = self.lock_state();
            if !state.has_page() {
                return Err(AskError::NoPage);
            }
            state.last_id += 1;
            let id = state.last_id;
            state.askers.insert(id, asker);
            state
                .requests
                .push_back(json!({ "id": id, "action": action, "arguments": arguments }));
            self.changed.notify_all();
            id
        };
        answer.recv_timeout(longest).map_err(|error| {
            let mut state = self.lock_state();
            state.askers.remove(&id);
            // A page that comes back later must not run what the assistant gave up on.
            state.requests.retain(|request| request["id"] != id);
            match error {
                RecvTimeoutError::Timeout => AskError::TimedOut,
                RecvTimeoutError::Disconnected => AskError::PageLeft,
            }
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;

    fn wait_in_thread(relay: &Arc<PageRelay>, page: &'static str) -> std::thread::JoinHandle<Json> {
        let waiting = relay.clone();
        let before = relay.lock_state().waiting_count;
        let thread = std::thread::spawn(move || waiting.wait_for_request(page, true));
        while relay.lock_state().waiting_count <= before {
            std::thread::yield_now();
        }
        thread
    }

    #[test]
    fn says_when_no_page_is_open() {
        let relay = PageRelay::default();
        assert_eq!(relay.ask_page("read", &json!({})), Err(AskError::NoPage));
    }

    #[test]
    fn carries_a_request_and_its_answer() {
        let relay = Arc::new(PageRelay::default());
        let page = wait_in_thread(&relay, "a");
        let asking = relay.clone();
        let asker = std::thread::spawn(move || asking.ask_page("read", &json!({ "x": 1 })));
        let request = page.join().unwrap()["request"].clone();
        assert_eq!((&request["action"], &request["arguments"]["x"]), (&json!("read"), &json!(1)));
        relay.receive_answer(request["id"].as_u64().unwrap(), json!("done"));
        assert_eq!(asker.join().unwrap(), Ok(json!("done")));
    }

    #[test]
    fn the_last_focused_page_replaces_the_other() {
        let relay = Arc::new(PageRelay::default());
        let first = wait_in_thread(&relay, "a");
        let waiting = relay.clone();
        let second = std::thread::spawn(move || waiting.wait_for_request("b", true));
        assert_eq!(first.join().unwrap(), json!({ "isReplaced": true }));
        relay.forget_page("b");
        assert_eq!(second.join().unwrap(), json!({ "isReplaced": true }));
    }

    #[test]
    fn drops_a_request_that_timed_out() {
        let relay = Arc::new(PageRelay::default());
        relay.lock_state().listening_page = Some("a".to_string());
        relay.lock_state().last_seen = Some(Instant::now());
        let result = relay.ask_page_within("read", &json!({}), Duration::from_millis(1));
        assert_eq!(result, Err(AskError::TimedOut));
        assert!(relay.lock_state().requests.is_empty());
    }
}
