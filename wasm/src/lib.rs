//! The engine of `lunarsolve --web` as WebAssembly. One `Engine` is one session, and the
//! answers have the shape of the /api/* answers of the web server.

use lunarsolve::api::{read_ranges, ApiSession};
use serde_json::{json, Value as Json};
use wasm_bindgen::prelude::*;

#[wasm_bindgen]
pub struct Engine {
    session: ApiSession,
}

#[wasm_bindgen]
impl Engine {
    /// Loads the math library. This takes a moment.
    #[wasm_bindgen(constructor)]
    pub fn open_session() -> Result<Engine, JsError> {
        let session = ApiSession::load_library().map_err(|message| JsError::new(&message))?;
        Ok(Engine { session })
    }

    /// Returns the JSON of /api/run.
    pub fn run_cell(&mut self, source: &str, waits_for_end: bool) -> String {
        self.session.run_cell_as_json(source, waits_for_end).to_string()
    }

    /// Returns the JSON of /api/split.
    pub fn split_into_cells(&mut self, source: &str) -> String {
        json!({ "cells": self.session.split_into_cells(source) }).to_string()
    }

    /// Returns the JSON of /api/docs.
    pub fn list_docs(&mut self) -> String {
        self.session.list_docs_as_json().to_string()
    }

    /// Takes the JSON of the ranges, [[start, end], ...], and the time `t`. Returns the bytes of /api/sample.
    pub fn sample_plot(
        &mut self,
        plot: usize,
        item: usize,
        ranges_json: &str,
        time: f64,
    ) -> Result<Vec<u8>, JsError> {
        let ranges: Json = serde_json::from_str(ranges_json).unwrap_or(Json::Null);
        let ranges = read_ranges(&ranges).ok_or_else(|| JsError::new("the ranges are not valid"))?;
        self.session
            .sample_plot_as_bytes(plot, item, &ranges, if time.is_finite() { time } else { 0.0 })
            .ok_or_else(|| JsError::new("this plot does not exist"))
    }
}
