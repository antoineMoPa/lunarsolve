//! `lunarsolve --web`: serves the page of /webui, which build.rs bundles, and the small API
//! that the page uses to run programs. The assistant connects to /mcp.

mod describe_cells;
mod describe_docs;
mod mcp;
mod page_relay;
mod sessions;

use std::io::{ErrorKind, Read};
use std::net::Ipv4Addr;
use std::sync::Arc;

use serde_json::{json, Value as Json};
use tiny_http::{Header, Method, Request, Response, Server};

use lunarsolve::api::read_ranges;
use mcp::{McpServer, PrivateNotebook};
use page_relay::PageRelay;
use sessions::SessionPool;

/// The browser keeps the notebook per address, and assistants save the address of /mcp, so the
/// port never changes on its own. The digits are those of pi.
pub const USUAL_PORT: u16 = 31416;
/// A running program occupies its thread, and stopping it needs another one.
const THREAD_COUNT: usize = 16;
const MAXIMUM_BODY_SIZE: u64 = 1 << 20;
/// The pictures and the results of a whole notebook, from our own page.
const MAXIMUM_ANSWER_SIZE: u64 = 64 << 20;

use lunarsolve_page::{PAGE, SCRIPT, STYLES};

#[derive(Default)]
struct Services {
    sessions: SessionPool,
    relay: PageRelay,
    private: PrivateNotebook,
}

/// Serves until the program ends. Only this computer can connect. Port 0 takes any free port.
pub fn run_web_server(port: u16) -> Result<(), String> {
    let server = Server::http((Ipv4Addr::LOCALHOST, port))
        .map_err(|error| explain_start_failure(port, error.as_ref()))?;
    let port = server.server_addr().to_ip().map_or(port, |address| address.port());
    println!("Lunarsolve runs at http://localhost:{port}\nCtrl-C to quit.");
    println!("To connect an AI assistant, add this MCP server to it (HTTP): http://localhost:{port}/mcp");

    let server = Arc::new(server);
    let services = Arc::new(Services::default());
    let threads: Vec<_> = (0..THREAD_COUNT)
        .map(|_| {
            let (server, services) = (server.clone(), services.clone());
            std::thread::spawn(move || {
                while let Ok(request) = server.recv() {
                    handle_request(request, &services, port);
                }
            })
        })
        .collect();
    for thread in threads {
        let _ = thread.join();
    }
    Ok(())
}

fn explain_start_failure(port: u16, error: &(dyn std::error::Error + 'static)) -> String {
    let kind = error.downcast_ref::<std::io::Error>().map(std::io::Error::kind);
    if kind != Some(ErrorKind::AddrInUse) {
        return format!("cannot start the web server on port {port}: {error}");
    }
    format!(
        "Port {port} is busy. Lunarsolve may run already: open http://localhost:{port}\n\
         Or stop that program, or choose another port: lunarsolve --web --port {}",
        port.checked_add(1).unwrap_or(USUAL_PORT)
    )
}

struct Reply {
    status: u16,
    content_type: &'static str,
    body: Vec<u8>,
}

impl Reply {
    fn build_json(status: u16, body: Json) -> Self {
        Reply {
            status,
            content_type: "application/json",
            body: body.to_string().into_bytes(),
        }
    }

    fn build_error(status: u16, message: &str) -> Self {
        Reply::build_json(status, json!({ "message": message }))
    }

    fn build_file(content_type: &'static str, text: &str) -> Self {
        Reply {
            status: 200,
            content_type,
            body: text.as_bytes().to_vec(),
        }
    }
}

fn handle_request(mut request: Request, services: &Services, port: u16) {
    let reply = choose_reply(&mut request, services, port);
    let build_header = |name: &str, value: &str| {
        Header::from_bytes(name, value).expect("the headers are valid ASCII")
    };
    let response = Response::from_data(reply.body)
        .with_status_code(reply.status)
        .with_header(build_header("Content-Type", reply.content_type))
        .with_header(build_header("Cache-Control", "no-store"));
    // The browser may have left already.
    let _ = request.respond(response);
}

fn choose_reply(request: &mut Request, services: &Services, port: u16) -> Reply {
    if !comes_from_this_computer(request, port) {
        return Reply::build_error(403, "open the page from this computer");
    }
    let path = request
        .url()
        .split('?')
        .next()
        .unwrap_or_default()
        .to_string();
    match (request.method(), path.as_str()) {
        (Method::Get, "/") => Reply::build_file("text/html; charset=utf-8", PAGE),
        (Method::Get, "/app.js") => Reply::build_file("text/javascript; charset=utf-8", SCRIPT),
        (Method::Get, "/app.css") => Reply::build_file("text/css; charset=utf-8", STYLES),
        (Method::Post, "/mcp") => match read_json(request, MAXIMUM_BODY_SIZE) {
            Some(message) => answer_mcp(&message, services, port),
            None => Reply::build_error(400, "expected a JSON request"),
        },
        // This server never sends messages on its own, so there is no stream to open.
        (_, "/mcp") => Reply::build_error(405, "send MCP messages with POST"),
        (Method::Post, path) => {
            let is_answer = path == "/api/assistant_answer";
            let maximum = if is_answer { MAXIMUM_ANSWER_SIZE } else { MAXIMUM_BODY_SIZE };
            match (path.strip_prefix("/api/"), read_json(request, maximum)) {
                (Some(action), Some(body)) => answer_relay_action(action, &body, &services.relay)
                    .unwrap_or_else(|| answer_action(action, &body, &services.sessions)),
                _ => Reply::build_error(400, "expected a JSON request"),
            }
        }
        _ => Reply::build_error(404, "there is nothing here"),
    }
}

/// Other web sites can send requests to this computer. They cannot use our address as the
/// host, nor send JSON without asking first, which this server never allows.
fn comes_from_this_computer(request: &Request, port: u16) -> bool {
    let host = read_header(request, "Host").unwrap_or_default();
    host == format!("localhost:{port}") || host == format!("127.0.0.1:{port}")
}

fn read_header(request: &Request, name: &'static str) -> Option<String> {
    let header = request
        .headers()
        .iter()
        .find(|header| header.field.equiv(name))?;
    Some(header.value.to_string())
}

fn read_json(request: &mut Request, maximum_size: u64) -> Option<Json> {
    if !read_header(request, "Content-Type")?.starts_with("application/json") {
        return None;
    }
    let mut body = Vec::new();
    request
        .as_reader()
        .take(maximum_size)
        .read_to_end(&mut body)
        .ok()?;
    serde_json::from_slice(&body).ok()
}

fn answer_mcp(message: &Json, services: &Services, port: u16) -> Reply {
    let server = McpServer {
        relay: &services.relay,
        sessions: &services.sessions,
        private: &services.private,
        port,
    };
    match server.answer_message(message) {
        Some(answer) => Reply::build_json(200, answer),
        None => Reply {
            status: 202,
            content_type: "application/json",
            body: Vec::new(),
        },
    }
}

/// What the page says to the assistant's side. None for the other actions.
fn answer_relay_action(action: &str, body: &Json, relay: &PageRelay) -> Option<Reply> {
    let page = body["page"].as_str().unwrap_or_default();
    let reply = match action {
        "assistant_wait" => relay.wait_for_request(page, body["takesOver"] == true),
        "assistant_answer" => {
            relay.receive_answer(body["id"].as_u64().unwrap_or_default(), body["answer"].clone());
            json!({})
        }
        "assistant_leave" => {
            relay.forget_page(page);
            json!({})
        }
        _ => return None,
    };
    Some(Reply::build_json(200, reply))
}

fn answer_action(action: &str, body: &Json, sessions: &SessionPool) -> Reply {
    if action == "open" {
        return match sessions.open_session() {
            Ok(id) => Reply::build_json(200, json!({ "session": id })),
            Err(message) => Reply::build_error(500, &message),
        };
    }
    let Some(session) = body["session"]
        .as_u64()
        .and_then(|id| sessions.find_session(id))
    else {
        return Reply::build_error(410, "this session has ended");
    };
    let ended = || Reply::build_error(410, "this session has ended");
    match action {
        "run" => {
            let Some(source) = body["source"].as_str() else {
                return Reply::build_error(400, "source is missing");
            };
            let waits_for_end = body["waitsForEnd"].as_bool().unwrap_or(false);
            session
                .run_cell(source.to_string(), waits_for_end)
                .map_or_else(ended, |result| Reply::build_json(200, result))
        }
        "split" => {
            let program = body["source"].as_str().unwrap_or_default().to_string();
            let cells = session.split_into_cells(program);
            cells.map_or_else(ended, |cells| {
                Reply::build_json(200, json!({ "cells": cells }))
            })
        }
        "docs" => session
            .list_docs()
            .map_or_else(ended, |docs| Reply::build_json(200, docs)),
        "stop" => {
            session.stop_program();
            Reply::build_json(200, json!({}))
        }
        "close" => {
            sessions.close_session(body["session"].as_u64().unwrap_or_default());
            Reply::build_json(200, json!({}))
        }
        "sample" => {
            let (plot, item) = (body["plot"].as_u64(), body["item"].as_u64());
            let (Some(plot), Some(item), Some(ranges)) = (plot, item, read_ranges(&body["ranges"]))
            else {
                return Reply::build_error(400, "plot, item or ranges are missing");
            };
            let time = body["time"].as_f64().filter(|time| time.is_finite()).unwrap_or(0.0);
            match session.sample_plot(plot as usize, item as usize, ranges, time) {
                None => ended(),
                Some(None) => Reply::build_error(404, "this plot does not exist"),
                Some(Some(body)) => Reply {
                    status: 200,
                    content_type: "application/octet-stream",
                    body,
                },
            }
        }
        _ => Reply::build_error(404, "unknown action"),
    }
}
