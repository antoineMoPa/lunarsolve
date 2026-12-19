//! The documentation that assistants read: the functions (lib/docs.lisp), the examples of the
//! Samples pane (webui/src/samples/sample_list.ts) and the tour of the language in the README.

use std::cmp::Reverse;

use serde_json::Value as Json;

use super::describe_cells::{list_items, read_text};

const README: &str = include_str!("../../../README.md");
const GUIDE_START: &str = "\n## Language\n";
const GUIDE_GROUP: &str = "Guide";
/// The helpers of the library, which the Docs pane leaves out too.
const HIDDEN_GROUP: &str = "Internal";
/// A search shows the best matches. A whole group has no limit.
const MAXIMUM_FUNCTION_COUNT: usize = 12;
const MAXIMUM_EXAMPLE_COUNT: usize = 6;

pub struct Documentation {
    /// { docs: [{ name, group, signature, summary, parameters, example }] }, from api.rs.
    functions: Json,
    /// [{ group, title, source }]
    examples: Vec<Json>,
}

impl Documentation {
    pub fn load(functions: Json) -> Result<Self, String> {
        if let Some(message) = functions["error"].as_str() {
            return Err(message.to_string());
        }
        let examples = serde_json::from_str(lunarsolve_page::SAMPLES).map_err(|error| error.to_string())?;
        Ok(Documentation { functions, examples })
    }

    fn list_functions(&self) -> impl Iterator<Item = &Json> {
        list_items(&self.functions, "docs").filter(|function| function["group"] != HIDDEN_GROUP)
    }

    /// The part of the README about the language.
    pub fn describe_guide(&self) -> String {
        let after = README.split_once(GUIDE_START).map_or("", |(_, after)| after);
        after.split("\n## ").next().unwrap_or_default().trim().to_string()
    }

    pub fn describe_functions(&self) -> String {
        describe_all(self.list_functions(), describe_function)
    }

    pub fn describe_examples(&self) -> String {
        describe_all(self.examples.iter(), describe_example)
    }

    /// The names of everything, to choose what to read.
    pub fn describe_index(&self) -> String {
        format!(
            "# Functions, by group\n{}\n\n# Examples, by group\n{}\n\n# Tour of the language\n{GUIDE_GROUP}",
            list_names_by_group(self.list_functions(), "name", ", "),
            list_names_by_group(self.examples.iter(), "title", "; "),
        )
    }

    /// Every function and example of a group, or the guide.
    pub fn describe_group(&self, group: &str) -> Result<String, String> {
        let group = group.trim().to_lowercase();
        if group == GUIDE_GROUP.to_lowercase() {
            return Ok(self.describe_guide());
        }
        let is_in_group = |item: &&Json| read_text(item, "group").to_lowercase() == group;
        let functions: Vec<&Json> = self.list_functions().filter(is_in_group).collect();
        let examples: Vec<&Json> = self.examples.iter().filter(is_in_group).collect();
        if functions.is_empty() && examples.is_empty() {
            return Err(format!("there is no group {group}. {}", self.describe_index()));
        }
        Ok(join_parts(&functions, &examples))
    }

    /// The best matches first.
    pub fn search(&self, query: &str) -> String {
        let words: Vec<String> = query
            .split(|letter: char| !letter.is_alphanumeric() && letter != '_')
            .filter(|word| !word.is_empty())
            .map(str::to_lowercase)
            .collect();
        let functions = sort_matches(self.list_functions(), &words, "name", "summary");
        let examples = sort_matches(self.examples.iter(), &words, "title", "source");
        if functions.is_empty() && examples.is_empty() {
            return format!("Nothing matches {query}.\n\n{}", self.describe_index());
        }
        let shown_functions = &functions[..functions.len().min(MAXIMUM_FUNCTION_COUNT)];
        let shown_examples = &examples[..examples.len().min(MAXIMUM_EXAMPLE_COUNT)];
        let mut text = join_parts(shown_functions, shown_examples);
        let hidden_functions = functions.len() - shown_functions.len();
        let hidden_examples = examples.len() - shown_examples.len();
        if hidden_functions + hidden_examples > 0 {
            text.push_str(&format!(
                "\n\n({hidden_functions} more functions and {hidden_examples} more examples match. \
                 Use more precise words, or read a whole group)"
            ));
        }
        text
    }
}

fn join_parts(functions: &[&Json], examples: &[&Json]) -> String {
    let mut parts = Vec::new();
    if !functions.is_empty() {
        parts.push(format!("# Functions\n\n{}", describe_all(functions.iter().copied(), describe_function)));
    }
    if !examples.is_empty() {
        parts.push(format!("# Examples\n\n{}", describe_all(examples.iter().copied(), describe_example)));
    }
    parts.join("\n\n")
}

fn describe_all<'a>(items: impl Iterator<Item = &'a Json>, describe: fn(&Json) -> String) -> String {
    items.map(describe).collect::<Vec<_>>().join("\n\n")
}

fn describe_function(function: &Json) -> String {
    let mut lines = vec![format!("{}: {}", read_text(function, "signature"), read_text(function, "summary"))];
    lines.extend(
        list_items(function, "parameters")
            .map(|parameter| format!("  {}: {}", read_text(parameter, "name"), read_text(parameter, "text"))),
    );
    let example = read_text(function, "example");
    if !example.is_empty() {
        lines.push(format!("  example: {}", example.replace('\n', "\n           ")));
    }
    lines.join("\n")
}

fn describe_example(example: &Json) -> String {
    let [group, title, source] = ["group", "title", "source"].map(|name| read_text(example, name));
    format!("## {group}: {title}\n{source}")
}

/// Keeps what holds at least one of the words. A title counts more than the rest, where a word
/// matches from its start: "low" finds "low-pass" and not "below".
fn sort_matches<'a>(
    items: impl Iterator<Item = &'a Json>,
    words: &[String],
    title: &str,
    body: &str,
) -> Vec<&'a Json> {
    let score_item = |item: &Json| -> usize {
        let name = read_text(item, title).to_lowercase();
        let rest = format!("{} {}", read_text(item, "group"), read_text(item, body)).to_lowercase();
        let score_word = |word: &String| match () {
            _ if name == *word => 20,
            _ if name.contains(word.as_str()) => 5,
            _ if rest.split(|letter: char| !letter.is_alphanumeric()).any(|other| other.starts_with(word.as_str())) => 2,
            _ => 0,
        };
        words.iter().map(score_word).sum()
    };
    let mut found: Vec<(usize, &Json)> =
        items.map(|item| (score_item(item), item)).filter(|(score, _)| *score > 0).collect();
    found.sort_by_key(|(score, _)| Reverse(*score));
    found.into_iter().map(|(_, item)| item).collect()
}

fn list_names_by_group<'a>(items: impl Iterator<Item = &'a Json>, title: &str, separator: &str) -> String {
    let mut groups: Vec<(&str, Vec<&str>)> = Vec::new();
    for item in items {
        let (group, name) = (read_text(item, "group"), read_text(item, title));
        match groups.iter_mut().find(|(other, _)| *other == group) {
            Some((_, names)) => names.push(name),
            None => groups.push((group, vec![name])),
        }
    }
    let lines: Vec<String> =
        groups.iter().map(|(group, names)| format!("{group}: {}", names.join(separator))).collect();
    lines.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn build_documentation() -> Documentation {
        let build_function = |name: &str| {
            json!({ "name": name, "group": "Plots", "signature": format!("{name}(f)"), "summary": "Draws.", "example": "plot(x)" })
        };
        Documentation::load(json!({ "docs": [
            build_function("plot_points"), build_function("plot"),
            { "name": "plot_helper", "group": "Internal", "signature": "plot_helper(f)", "summary": "Below." },
        ] })).unwrap()
    }

    #[test]
    fn finds_the_named_function_first() {
        let found = build_documentation().search("plot");
        assert!(found.starts_with("# Functions\n\nplot(f): Draws.\n  example: plot(x)"), "{found}");
        assert!(found.contains("# Examples") && found.contains("more examples match"), "{found}");
        assert!(!found.contains("plot_helper"));
        assert!(!build_documentation().search("raw").contains("# Functions\n"));
        assert!(build_documentation().search("zzzz").starts_with("Nothing matches"));
    }

    #[test]
    fn gives_every_example_and_the_guide() {
        let documentation = build_documentation();
        let examples = documentation.describe_examples();
        assert!(examples.matches("\n## ").count() > 100);
        let index = documentation.describe_index();
        assert!(documentation.examples.iter().all(|example| index.contains(read_text(example, "title"))));
        assert!(documentation.describe_group("basics").unwrap().contains("## Basics: Exact fractions\n1/3 + 1/6"));
        assert!(documentation.describe_group("nope").is_err());
        let guide = documentation.describe_group("guide").unwrap();
        assert!(guide.starts_with("```") && guide.ends_with('.') && !guide.contains("## Add a function"), "{guide}");
    }
}
