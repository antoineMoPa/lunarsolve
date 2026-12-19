//! The API that the page reads (webui/src/engine/engine_client.ts): JSON for cells and plots,
//! bytes for samples. `lunarsolve --web` serves it over HTTP and the wasm crate calls it directly.

use std::sync::atomic::AtomicBool;
use std::sync::Arc;

use serde_json::{json, Value as Json};

use lunarsolve_plotting::plot::{Plot, PlotKind, Shape};
use lunarsolve_plotting::plotting::glsl::GLSL_HELPERS;
use lunarsolve_plotting::plotting::Range;
use crate::session::{CellResult, Output, Session};
use lunarsolve_vm::value::Value;

/// A session and the plots that it made, because the page asks for their shapes later.
pub struct ApiSession {
    session: Session,
    plots: Vec<Plot>,
}

impl ApiSession {
    pub fn load_library() -> Result<Self, String> {
        Ok(ApiSession {
            session: Session::load_library()?,
            plots: Vec::new(),
        })
    }

    pub fn get_stop_flag(&self) -> Arc<AtomicBool> {
        self.session.get_stop_flag()
    }

    /// With `waits_for_end`, a program that stops in the middle of a block does not run, and
    /// the result says that it needs more lines.
    pub fn run_cell_as_json(&mut self, source: &str, waits_for_end: bool) -> Json {
        if waits_for_end && self.session.needs_more_lines(source) {
            return json!({ "needsMoreLines": true });
        }
        describe_cell_result(self.session.run_cell(source), &mut self.plots)
    }

    pub fn split_into_cells(&mut self, program: &str) -> Vec<String> {
        self.session.split_into_cells(program)
    }

    /// The documentation of the functions and symbols, for the Docs pane.
    pub fn list_docs_as_json(&mut self) -> Json {
        match self.session.list_symbol_docs() {
            Ok(docs) => json!({ "docs": describe_symbol_docs(&docs) }),
            Err(message) => json!({ "docs": [], "error": message }),
        }
    }

    /// None if the plot or the item does not exist.
    pub fn sample_plot_as_bytes(
        &mut self,
        plot: usize,
        item: usize,
        ranges: &[Range],
        time: f64,
    ) -> Option<Vec<u8>> {
        let shape = self.plots.get_mut(plot)?.sample_item(item, ranges, time)?;
        Some(encode_shape(&shape))
    }
}

/// Reads the list of lib/docs.lisp. An entry of another shape is left out.
fn describe_symbol_docs(docs: &Value) -> Vec<Json> {
    let read_items = |value: &Value| match value {
        Value::List(items) => items.copy_to_vec(),
        _ => Vec::new(),
    };
    read_items(docs)
        .iter()
        .filter_map(|doc| {
            let [name, group, signature, summary, parameters, example] = &read_items(doc)[..] else {
                return None;
            };
            let parameters: Vec<Json> = read_items(parameters)
                .iter()
                .filter_map(|parameter| match &read_items(parameter)[..] {
                    [name, text] => Some(json!({
                        "name": name.format_for_reading(), "text": text.format_for_reading(),
                    })),
                    _ => None,
                })
                .collect();
            Some(json!({
                "name": name.format_for_reading(), "group": group.format_for_reading(),
                "signature": signature.format_for_reading(), "summary": summary.format_for_reading(),
                "parameters": parameters, "example": example.format_for_reading(),
            }))
        })
        .collect()
}

/// Moves the plots into the list, because the page asks for their shapes later.
pub fn describe_cell_result(result: CellResult, plots: &mut Vec<Plot>) -> Json {
    let outputs: Vec<Json> = result
        .outputs
        .into_iter()
        .map(|output| match output {
            Output::Text(text) => json!({ "kind": "text", "text": text }),
            Output::Formula { text, latex } => {
                json!({ "kind": "formula", "text": text, "latex": latex })
            }
            Output::Media(media) => media.describe_as_json(),
            Output::Plot(plot) => {
                let description = describe_plot(&plot, plots.len());
                plots.push(plot);
                description
            }
        })
        .collect();
    let error = result
        .error
        .map(|error| json!({ "message": error.message, "undefinedName": error.undefined_name }));
    json!({ "outputs": outputs, "error": error })
}

fn describe_plot(plot: &Plot, id: usize) -> Json {
    let shape = match plot.kind {
        PlotKind::Curves => "curves",
        PlotKind::Contours => "contours",
        PlotKind::Heights => "heights",
        PlotKind::Surfaces => "surfaces",
        PlotKind::Heatmap => "heatmap",
        PlotKind::Volume => "volume",
        PlotKind::Spherical => "spherical",
        PlotKind::Complex => "complex",
        PlotKind::Fractal => "fractal",
    };
    let items: Vec<Json> = plot
        .items
        .iter()
        .map(|item| match &item.gpu {
            Some(gpu) => json!({
                "text": item.text, "latex": item.latex, "glsl": gpu.glsl,
                "iterations": gpu.iterations, "isJulia": gpu.is_julia,
            }),
            None => json!({ "text": item.text, "latex": item.latex }),
        })
        .collect();
    let axes: Vec<&str> = plot.axis_names.iter().map(|name| &**name).collect();
    let ranges: Vec<[f64; 2]> = plot
        .ranges
        .iter()
        .map(|range| [range.start, range.end])
        .collect();
    let mut description = json!({
        "kind": "plot", "id": id, "shape": shape, "axes": axes, "ranges": ranges, "items": items,
    });
    if let Some(range) = plot.color_range {
        description["colorRange"] = json!([range.start, range.end]);
    }
    if let Some(time) = plot.time {
        description["time"] = json!([time.start, time.end]);
    }
    if matches!(plot.kind, PlotKind::Complex | PlotKind::Fractal) {
        description["shaderHelpers"] = json!(GLSL_HELPERS);
    }
    description
}

/// Reads [[start, end], ...]. Returns None for anything else, or an empty range.
pub fn read_ranges(value: &Json) -> Option<Vec<Range>> {
    value
        .as_array()?
        .iter()
        .map(|range| {
            let (start, end) = (range.get(0)?.as_f64()?, range.get(1)?.as_f64()?);
            (start < end).then_some(Range { start, end })
        })
        .collect()
}

/// Little endian. Lines and segments: x and y as 64-bit floats for each point.
/// Meshes: the number of vertices, triangles and colored values (one per vertex, or 0), then
/// positions, normals and values as 32-bit floats, then the three vertices of each triangle.
/// Grids: the number of points along each axis, then the values as 32-bit floats.
pub fn encode_shape(shape: &Shape) -> Vec<u8> {
    match shape {
        Shape::Grid(grid) => grid
            .sides
            .iter()
            .flat_map(|side| (*side as u32).to_le_bytes())
            .chain(grid.values.iter().flat_map(|value| value.to_le_bytes()))
            .collect(),
        Shape::Line(points) | Shape::Segments(points) => points
            .iter()
            .flatten()
            .flat_map(|number| number.to_le_bytes())
            .collect(),
        Shape::Mesh(mesh) => {
            let counts = [mesh.positions.len() as u32, mesh.triangles.len() as u32, mesh.values.len() as u32];
            let vectors = mesh.positions.iter().chain(&mesh.normals).flatten().chain(&mesh.values);
            counts
                .iter()
                .flat_map(|count| count.to_le_bytes())
                .chain(vectors.flat_map(|number| number.to_le_bytes()))
                .chain(
                    mesh.triangles
                        .iter()
                        .flatten()
                        .flat_map(|index| index.to_le_bytes()),
                )
                .collect()
        }
    }
}
