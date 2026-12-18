//! `lunarsolve --web`: serves the page of /webui, which build.rs bundles, and the small API
//! that the page uses to run programs.

mod sessions;

use std::io::Read;
use std::net::Ipv4Addr;
use std::sync::Arc;

use serde_json::{json, Value as Json};
use tiny_http::{Header, Method, Request, Response, Server};

use lunarsolve::api::read_ranges;
use sessions::SessionPool;

/// The browser keeps the notebook per address, so the port should not change between runs.
const USUAL_PORT: u16 = 4747;
/// A running program occupies its thread, and stopping it needs another one.
const THREAD_COUNT: usize = 16;
const MAXIMUM_BODY_SIZE: u64 = 1 << 20;

const PAGE: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/index.html"));
const SCRIPT: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/app.js"));
const STYLES: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/app.css"));

/// Serves until the program ends. Only this computer can connect.
pub fn run_web_server() -> Result<(), String> {
    let listen_on = |port: u16| Server::http((Ipv4Addr::LOCALHOST, port));
    let server = listen_on(USUAL_PORT)
        .or_else(|_| listen_on(0))
        .map_err(|error| format!("cannot start the web server: {error}"))?;
    let port = server
        .server_addr()
        .to_ip()
        .map_or(USUAL_PORT, |address| address.port());
    println!("Lunarsolve runs at http://localhost:{port}\nCtrl-C to quit.");

    let server = Arc::new(server);
    let sessions = Arc::new(SessionPool::default());
    let threads: Vec<_> = (0..THREAD_COUNT)
        .map(|_| {
            let (server, sessions) = (server.clone(), sessions.clone());
            std::thread::spawn(move || {
                while let Ok(request) = server.recv() {
                    handle_request(request, &sessions, port);
                }
            })
        })
        .collect();
    for thread in threads {
        let _ = thread.join();
    }
    Ok(())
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

fn handle_request(mut request: Request, sessions: &SessionPool, port: u16) {
    let reply = choose_reply(&mut request, sessions, port);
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

fn choose_reply(request: &mut Request, sessions: &SessionPool, port: u16) -> Reply {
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
        (Method::Post, path) => match (path.strip_prefix("/api/"), read_json(request)) {
            (Some(action), Some(body)) => answer_action(action, &body, sessions),
            _ => Reply::build_error(400, "expected a JSON request"),
        },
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

fn read_json(request: &mut Request) -> Option<Json> {
    if !read_header(request, "Content-Type")?.starts_with("application/json") {
        return None;
    }
    let mut body = Vec::new();
    request
        .as_reader()
        .take(MAXIMUM_BODY_SIZE)
        .read_to_end(&mut body)
        .ok()?;
    serde_json::from_slice(&body).ok()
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
