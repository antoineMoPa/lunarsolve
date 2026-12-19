//! The MCP server of `lunarsolve --web`, at /mcp: the assistant reads and writes the open notebook.
//! JSON-RPC over HTTP, where every request gets one JSON reply. page_relay.rs talks to the page.

use std::sync::mpsc::channel;
use std::sync::{Mutex, PoisonError};

use serde_json::{json, Value as Json};

use super::describe_cells::{describe_cell, describe_result};
use super::describe_docs::Documentation;
use super::page_relay::{AskError, PageRelay, LONGEST_ANSWER};
use super::sessions::{SessionHandle, SessionPool};

/// The newest first: a client that asks for another version gets this one.
const PROTOCOL_VERSIONS: [&str; 3] = ["2025-06-18", "2025-03-26", "2024-11-05"];

const RESOURCE_PREFIX: &str = "lunarsolve://";

const INSTRUCTIONS: &str = "\
Lunarsolve is an exact math notebook that the user has open in a browser. You share it with them: \
they see your cells appear, and they edit theirs. Use it to compute instead of doing algebra by hand.
Language: exact fractions, `x = 3` assigns, `f(n) = n^2` defines, `unknown x, y` declares symbols before \
you use them, `==` writes an equation, `i` is the imaginary unit, lists are [1, 2] and start at 1, `#` \
starts a comment. Blocks (function, for k in 1..n, if) finish with `end`. Examples: \
solve(x^2 == 4), derive(sin(x)), approx(pi), plot(sin(x), x/3).
Call search_docs before you use a function that you do not know: it also has examples that run as they are. Cells run from top to bottom and share \
their variables. Prefer add_cell: edit_cell runs the whole notebook again. Results of plots, circuits \
and images are pictures: look at them with view_cell.\n\
A cell where every line starts with `# ` is a text cell: it shows Markdown, with LaTeX between $ or $$ signs.";

/// What runs when no page is open.
#[derive(Default)]
pub struct PrivateNotebook {
    state: Mutex<PrivateState>,
}

#[derive(Default)]
struct PrivateState {
    session: Option<u64>,
    cells: Vec<Json>,
}

pub struct McpServer<'a> {
    pub relay: &'a PageRelay,
    pub sessions: &'a SessionPool,
    pub private: &'a PrivateNotebook,
    pub port: u16,
}

type Content = Vec<Json>;

fn build_text(text: impl Into<String>) -> Content {
    vec![json!({ "type": "text", "text": text.into() })]
}

fn list_tools() -> Json {
    let build_tool = |name: &str, description: &str, properties: Json, required: &[&str], reads_only: bool| {
        json!({
            "name": name, "description": description,
            "inputSchema": { "type": "object", "properties": properties, "required": required },
            "annotations": { "readOnlyHint": reads_only, "destructiveHint": false, "openWorldHint": false },
        })
    };
    let cell = json!({ "type": "string", "description": "The id of the cell, from read_notebook or add_cell" });
    json!([
        build_tool("read_notebook", "Reads every cell of the notebook that the user has open: id, source, results as text, errors.", json!({}), &[], true),
        build_tool("add_cell", "Adds a cell at the end of the user's notebook, runs it and returns its results. The user sees it appear.",
            json!({ "source": { "type": "string", "description": "Lunarsolve code, one or more lines" } }), &["source"], false),
        build_tool("edit_cell", "Replaces the source of a cell, then runs the whole notebook again.",
            json!({ "cell": cell, "source": { "type": "string", "description": "The new code of the cell" } }), &["cell", "source"], false),
        build_tool("view_cell", "Takes a picture of the results of a cell as the user sees them: plots (with their zoom and time), circuits, scopes, images.",
            json!({ "cell": cell }), &["cell"], true),
        build_tool("search_docs", "The documentation of the lunarsolve language: functions with their parameters, and examples that run. \
                Give a query, or a group to read all of it. With neither, lists every function, example and group.",
            json!({
                "query": { "type": "string", "description": "Words or a function name, like: matrix eigenvalues" },
                "group": { "type": "string", "description": "The name of a group, like: Plots. \"Guide\" is the tour of the language" },
            }), &[], true),
    ])
}

/// For assistants that let people attach documents. search_docs gives the same texts in parts.
fn list_resources() -> Json {
    let build_resource = |name: &str, title: &str, description: &str| {
        json!({
            "uri": format!("{RESOURCE_PREFIX}{name}"), "name": name, "title": title,
            "description": description, "mimeType": "text/markdown",
        })
    };
    json!([
        build_resource("guide", "Lunarsolve guide", "A tour of the language"),
        build_resource("functions", "Lunarsolve functions", "Every function, with its parameters and an example"),
        build_resource("examples", "Lunarsolve examples", "Every example of the Samples pane. Each one runs alone"),
    ])
}

fn build_error(id: &Json, code: i32, message: &str) -> Json {
    json!({ "jsonrpc": "2.0", "id": id, "error": { "code": code, "message": message } })
}

impl McpServer<'_> {
    /// Returns None for a notification, which gets no reply.
    pub fn answer_message(&self, message: &Json) -> Option<Json> {
        let id = message.get("id")?;
        let parameters = &message["params"];
        let result = match message["method"].as_str().unwrap_or_default() {
            "initialize" => {
                let asked = parameters["protocolVersion"].as_str().unwrap_or_default();
                let version = PROTOCOL_VERSIONS.iter().find(|version| **version == asked);
                json!({
                    "protocolVersion": version.unwrap_or(&PROTOCOL_VERSIONS[0]),
                    "capabilities": { "tools": {}, "resources": {} },
                    "serverInfo": { "name": "lunarsolve", "version": env!("CARGO_PKG_VERSION") },
                    "instructions": INSTRUCTIONS,
                })
            }
            "ping" => json!({}),
            "tools/list" => json!({ "tools": list_tools() }),
            "tools/call" => {
                let name = parameters["name"].as_str().unwrap_or_default();
                let (content, is_error) = match self.call_tool(name, &parameters["arguments"]) {
                    Ok(content) => (content, false),
                    Err(message) => (build_text(message), true),
                };
                json!({ "content": content, "isError": is_error })
            }
            "resources/list" => json!({ "resources": list_resources() }),
            "resources/templates/list" => json!({ "resourceTemplates": [] }),
            "resources/read" => {
                let uri = parameters["uri"].as_str().unwrap_or_default();
                match self.read_resource(uri) {
                    Ok(text) => json!({ "contents": [{ "uri": uri, "mimeType": "text/markdown", "text": text }] }),
                    Err(message) => return Some(build_error(id, -32002, &message)),
                }
            }
            method => return Some(build_error(id, -32601, &format!("unknown method {method}"))),
        };
        Some(json!({ "jsonrpc": "2.0", "id": id, "result": result }))
    }

    fn call_tool(&self, name: &str, arguments: &Json) -> Result<Content, String> {
        let read_text = |name: &str| {
            let text = arguments[name].as_str().filter(|text| !text.trim().is_empty());
            text.ok_or_else(|| format!("{name} is missing"))
        };
        match name {
            "read_notebook" => self.read_notebook(),
            "add_cell" => self.add_cell(read_text("source")?),
            "edit_cell" => {
                read_text("cell")?;
                read_text("source")?;
                let answer = self.ask_open_page("edit_cell", arguments)?;
                Ok(build_text(describe_edit(&answer)))
            }
            "view_cell" => {
                read_text("cell")?;
                let answer = self.ask_open_page("view_cell", arguments)?;
                let picture = answer["png"].as_str().ok_or("the page sent no picture")?;
                Ok(vec![json!({ "type": "image", "data": picture, "mimeType": "image/png" })])
            }
            "search_docs" => {
                let documentation = self.load_documentation()?;
                let text = match (read_text("group"), read_text("query")) {
                    (Ok(group), _) => documentation.describe_group(group)?,
                    (_, Ok(query)) => documentation.search(query),
                    _ => documentation.describe_index(),
                };
                Ok(build_text(text))
            }
            _ => Err(format!("unknown tool {name}")),
        }
    }

    fn load_documentation(&self) -> Result<Documentation, String> {
        let functions = self.find_private_session()?.list_docs().ok_or("the session ended")?;
        Documentation::load(functions)
    }

    fn read_resource(&self, uri: &str) -> Result<String, String> {
        let documentation = self.load_documentation()?;
        match uri.strip_prefix(RESOURCE_PREFIX) {
            Some("guide") => Ok(documentation.describe_guide()),
            Some("functions") => Ok(documentation.describe_functions()),
            Some("examples") => Ok(documentation.describe_examples()),
            _ => Err(format!("there is no resource {uri}")),
        }
    }

    fn read_notebook(&self) -> Result<Content, String> {
        let (cells, note) = match self.ask_page("read_notebook", &json!({}))? {
            Some(answer) => (answer["cells"].as_array().cloned().unwrap_or_default(), String::new()),
            None => {
                let state = self.private.state.lock().unwrap_or_else(PoisonError::into_inner);
                (state.cells.clone(), format!("{}\n\n", self.describe_missing_page()))
            }
        };
        if cells.is_empty() {
            return Ok(build_text(format!("{note}The notebook is empty.")));
        }
        let cells: Vec<String> = cells.iter().map(describe_cell).collect();
        Ok(build_text(format!("{note}{}", cells.join("\n\n"))))
    }

    fn add_cell(&self, source: &str) -> Result<Content, String> {
        if let Some(answer) = self.ask_page("add_cell", &json!({ "source": source }))? {
            return Ok(build_text(describe_cell(&answer["cell"])));
        }
        let result = run_for_a_while(&self.find_private_session()?, source)?;
        let mut state = self.private.state.lock().unwrap_or_else(PoisonError::into_inner);
        let text = format!("{}\n\n{}", self.describe_missing_page(), describe_result(&result));
        let id = format!("private-{}", state.cells.len() + 1);
        state.cells.push(json!({ "id": id, "source": source, "result": result }));
        Ok(build_text(text))
    }

    fn describe_missing_page(&self) -> String {
        format!(
            "No notebook is open, so this is a private session that the user does not see, without pictures. \
             The user can open http://localhost:{}",
            self.port
        )
    }

    /// Returns None if no page is open.
    fn ask_page(&self, action: &str, arguments: &Json) -> Result<Option<Json>, String> {
        match self.relay.ask_page(action, arguments) {
            Ok(answer) => match answer["error"].as_str() {
                Some(message) => Err(message.to_string()),
                None => Ok(Some(answer)),
            },
            Err(AskError::NoPage) => Ok(None),
            Err(AskError::PageLeft) => Err("the user closed the notebook".to_string()),
            Err(AskError::TimedOut) => Err(format!(
                "no answer after {} s. The program may still run: the user can press Stop, and read_notebook \
                 shows the results later. If the tab sleeps, the user can bring it forward",
                LONGEST_ANSWER.as_secs()
            )),
        }
    }

    fn ask_open_page(&self, action: &str, arguments: &Json) -> Result<Json, String> {
        self.ask_page(action, arguments)?
            .ok_or_else(|| format!("no notebook is open. The user can open http://localhost:{}", self.port))
    }

    fn find_private_session(&self) -> Result<SessionHandle, String> {
        let mut state = self.private.state.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some(session) = state.session.and_then(|id| self.sessions.find_session(id)) {
            return Ok(session);
        }
        let id = self.sessions.open_session()?;
        // The variables of the older session are gone, and so are its cells.
        *state = PrivateState { session: Some(id), cells: Vec::new() };
        self.sessions.find_session(id).ok_or_else(|| "the session ended".to_string())
    }
}

/// Nobody can press Stop in a private session, so the time is limited.
fn run_for_a_while(session: &SessionHandle, source: &str) -> Result<Json, String> {
    let (done, is_done) = channel::<()>();
    let stopped = session.clone();
    std::thread::spawn(move || {
        if is_done.recv_timeout(LONGEST_ANSWER).is_err() {
            stopped.stop_program();
        }
    });
    let result = session.run_cell(source.to_string(), false);
    let _ = done.send(());
    result.ok_or_else(|| "the session ended".to_string())
}

/// The edited cell, then the other cells that fail now.
fn describe_edit(answer: &Json) -> String {
    let mut text = describe_cell(&answer["cell"]);
    let failing: Vec<String> = answer["cells"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|cell| cell["id"] != answer["cell"]["id"] && !cell["result"]["error"].is_null())
        .map(describe_cell)
        .collect();
    if !failing.is_empty() {
        text.push_str("\n\nOther cells with an error:\n\n");
        text.push_str(&failing.join("\n\n"));
    }
    text
}
