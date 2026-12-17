//! Converts results into what web/src/engine_client.ts reads.

use lunarsolve::plot::{Plot, PlotKind, Shape};
use lunarsolve::plotting::glsl::GLSL_HELPERS;
use lunarsolve::plotting::Range;
use lunarsolve::session::{CellResult, Output};
use serde_json::{json, Value as Json};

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
/// Meshes: the number of vertices and triangles, then positions and normals as 32-bit floats,
/// then the three vertices of each triangle.
pub fn encode_shape(shape: &Shape) -> Vec<u8> {
    match shape {
        Shape::Line(points) | Shape::Segments(points) => points
            .iter()
            .flatten()
            .flat_map(|number| number.to_le_bytes())
            .collect(),
        Shape::Mesh(mesh) => {
            let counts = [mesh.positions.len() as u32, mesh.triangles.len() as u32];
            let vectors = mesh.positions.iter().chain(&mesh.normals).flatten();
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
