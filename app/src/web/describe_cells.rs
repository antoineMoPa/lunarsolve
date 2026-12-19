//! Cells and their results as the text that the assistant reads.

use serde_json::Value as Json;

/// A long list of numbers would fill the context of the assistant.
const LONGEST_OUTPUT: usize = 4000;

pub fn read_text<'a>(value: &'a Json, name: &str) -> &'a str {
    value[name].as_str().unwrap_or_default()
}

pub fn list_items<'a>(value: &'a Json, name: &str) -> impl Iterator<Item = &'a Json> {
    value[name].as_array().into_iter().flatten()
}

/// A cell of the page: { id, source, result }, where the result is null until it ran.
pub fn describe_cell(cell: &Json) -> String {
    let source = read_text(cell, "source").replace('\n', "\n  ");
    let result = match &cell["result"] {
        Json::Null => "(did not run yet)".to_string(),
        result => describe_result(result),
    };
    format!("[cell {}]\n> {source}\n{result}", read_text(cell, "id"))
}

/// A result of api.rs: { outputs, error }.
pub fn describe_result(result: &Json) -> String {
    let mut lines: Vec<String> = list_items(result, "outputs").map(describe_output).collect();
    if let Some(message) = result["error"]["message"].as_str() {
        lines.push(format!("error: {message}"));
    }
    if lines.is_empty() {
        lines.push("(no output)".to_string());
    }
    lines.join("\n")
}

fn describe_output(output: &Json) -> String {
    match read_text(output, "kind") {
        "formula" | "text" => shorten_text(read_text(output, "text")),
        "plot" => describe_plot(output),
        "image" => format!("[image, {} by {} pixels]", output["width"], output["height"]),
        "sound" => format!("[sound, {} samples at {} Hz. You cannot hear it]", output["count"], output["rate"]),
        kind => format!("[{kind} picture] {}", shorten_text(read_text(output, "text"))).trim_end().to_string(),
    }
}

fn describe_plot(plot: &Json) -> String {
    let formulas: Vec<&str> = list_items(plot, "items").map(|item| read_text(item, "text")).collect();
    let mut ranges: Vec<String> = list_items(plot, "axes")
        .zip(list_items(plot, "ranges"))
        .map(|(axis, range)| format!("{} from {} to {}", axis.as_str().unwrap_or_default(), range[0], range[1]))
        .collect();
    if let Json::Array(time) = &plot["time"] {
        if let [start, end] = &time[..] {
            ranges.push(format!("animated, t from {start} to {end}"));
        }
    }
    let formulas = shorten_text(&formulas.join(", "));
    format!("[plot of {}: {formulas}; {}]", read_text(plot, "shape"), ranges.join(", "))
}

fn shorten_text(text: &str) -> String {
    match text.char_indices().nth(LONGEST_OUTPUT) {
        Some((end, _)) => format!("{}... ({} characters in all)", &text[..end], text.chars().count()),
        None => text.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn describes_a_cell_with_every_kind_of_result() {
        let cell = json!({ "id": "ab12", "source": "a\nb", "result": {
            "outputs": [
                { "kind": "formula", "text": "x^2", "latex": "x^{2}" },
                { "kind": "plot", "shape": "curves", "axes": ["x"], "ranges": [[-1.0, 2.5]], "items": [{ "text": "sin(x)" }], "time": [0.0, 3.0] },
                { "kind": "scope" },
            ],
            "error": { "message": "q is not defined" },
        }});
        assert_eq!(
            describe_cell(&cell),
            "[cell ab12]\n> a\n  b\nx^2\n[plot of curves: sin(x); x from -1.0 to 2.5, animated, t from 0.0 to 3.0]\n[scope picture]\nerror: q is not defined"
        );
        assert!(describe_cell(&json!({ "id": "a", "source": "1", "result": null })).ends_with("(did not run yet)"));
    }

    #[test]
    fn shortens_long_texts_between_characters() {
        let text = "é".repeat(LONGEST_OUTPUT + 1);
        assert!(shorten_text(&text).ends_with("é... (4001 characters in all)"));
    }
}
