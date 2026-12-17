//! Each open page has its own session, on its own thread.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::{SystemTime, UNIX_EPOCH};

use lunarsolve::plot::{Plot, Shape};
use lunarsolve::plotting::Range;
use lunarsolve::session::Session;
use serde_json::{json, Value as Json};

use super::responses::describe_cell_result;

/// Pages do not say when they close, so a new session replaces the least used one.
const MAXIMUM_SESSION_COUNT: usize = 12;
/// Formulas can nest deeply, and Rust recurses on them.
const STACK_SIZE: usize = 64 << 20;

enum Task {
    Run {
        source: String,
        waits_for_end: bool,
        reply: Sender<Json>,
    },
    Split {
        program: String,
        reply: Sender<Vec<String>>,
    },
    Sample {
        plot: usize,
        item: usize,
        ranges: Vec<Range>,
        reply: Sender<Option<Shape>>,
    },
}

/// Sends tasks to the thread of a session. Every method returns None if the thread ended.
#[derive(Clone)]
pub struct SessionHandle {
    tasks: Sender<Task>,
    stop_flag: Arc<AtomicBool>,
}

impl SessionHandle {
    /// With `waits_for_end`, a program that stops in the middle of a block does not run, and
    /// the result says that it needs more lines.
    pub fn run_cell(&self, source: String, waits_for_end: bool) -> Option<Json> {
        self.ask_session(|reply| Task::Run {
            source,
            waits_for_end,
            reply,
        })
    }

    pub fn split_into_cells(&self, program: String) -> Option<Vec<String>> {
        self.ask_session(|reply| Task::Split { program, reply })
    }

    pub fn sample_plot(
        &self,
        plot: usize,
        item: usize,
        ranges: Vec<Range>,
    ) -> Option<Option<Shape>> {
        self.ask_session(|reply| Task::Sample {
            plot,
            item,
            ranges,
            reply,
        })
    }

    pub fn stop_program(&self) {
        self.stop_flag.store(true, Ordering::Relaxed);
    }

    fn ask_session<Answer>(
        &self,
        build_task: impl FnOnce(Sender<Answer>) -> Task,
    ) -> Option<Answer> {
        let (reply, answer) = channel();
        self.tasks.send(build_task(reply)).ok()?;
        answer.recv().ok()
    }
}

#[derive(Default)]
pub struct SessionPool {
    state: Mutex<PoolState>,
}

#[derive(Default)]
struct PoolState {
    last_id: u64,
    /// Counts the uses of any session, to order them.
    clock: u64,
    sessions: BTreeMap<u64, (SessionHandle, u64)>,
}

impl SessionPool {
    fn lock_state(&self) -> MutexGuard<'_, PoolState> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub fn open_session(&self) -> Result<u64, String> {
        let handle = start_session_thread()?;
        let mut state = self.lock_state();
        if state.sessions.len() >= MAXIMUM_SESSION_COUNT {
            let oldest = state.sessions.iter().min_by_key(|(_, (_, used))| *used);
            if let Some(id) = oldest.map(|(id, _)| *id) {
                if let Some((handle, _)) = state.sessions.remove(&id) {
                    handle.stop_program();
                }
            }
        }
        // An open page may still hold an id from before a restart, so ids start from the time.
        state.last_id = read_clock().max(state.last_id + 1);
        state.clock += 1;
        let (id, clock) = (state.last_id, state.clock);
        state.sessions.insert(id, (handle, clock));
        Ok(id)
    }

    /// Also stops its program.
    pub fn close_session(&self, id: u64) {
        if let Some((handle, _)) = self.lock_state().sessions.remove(&id) {
            handle.stop_program();
        }
    }

    pub fn find_session(&self, id: u64) -> Option<SessionHandle> {
        let mut state = self.lock_state();
        state.clock += 1;
        let clock = state.clock;
        let (handle, used) = state.sessions.get_mut(&id)?;
        *used = clock;
        Some(handle.clone())
    }
}

fn read_clock() -> u64 {
    let elapsed = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default();
    elapsed.as_millis() as u64
}

fn start_session_thread() -> Result<SessionHandle, String> {
    let (tasks, received_tasks) = channel();
    let (started, start) = channel();
    std::thread::Builder::new()
        .stack_size(STACK_SIZE)
        .spawn(move || match Session::load_library() {
            Ok(session) => {
                let stop_flag = session.get_stop_flag();
                let _ = started.send(Ok(stop_flag.clone()));
                serve_session(session, &stop_flag, &received_tasks);
            }
            Err(message) => {
                let _ = started.send(Err(message));
            }
        })
        .map_err(|error| error.to_string())?;
    let stop_flag = start.recv().map_err(|error| error.to_string())??;
    Ok(SessionHandle { tasks, stop_flag })
}

/// Ends when the pool and every request dropped their handle.
fn serve_session(mut session: Session, stop_flag: &AtomicBool, tasks: &Receiver<Task>) {
    let mut plots: Vec<Plot> = Vec::new();
    while let Ok(task) = tasks.recv() {
        // A page that left does not read its answer, so failing to send is fine.
        match task {
            Task::Run {
                source,
                waits_for_end,
                reply,
            } => {
                // A late stop must not end the next program.
                stop_flag.store(false, Ordering::Relaxed);
                let answer = if waits_for_end && session.needs_more_lines(&source) {
                    json!({ "needsMoreLines": true })
                } else {
                    describe_cell_result(session.run_cell(&source), &mut plots)
                };
                let _ = reply.send(answer);
            }
            Task::Split { program, reply } => {
                let _ = reply.send(session.split_into_cells(&program));
            }
            Task::Sample {
                plot,
                item,
                ranges,
                reply,
            } => {
                let shape = plots
                    .get_mut(plot)
                    .and_then(|plot| plot.sample_item(item, &ranges));
                let _ = reply.send(shape);
            }
        }
    }
}
