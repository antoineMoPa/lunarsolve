//! Records a session, so that `save("play.math")` can write it as a program that runs again.

use std::fs::OpenOptions;
use std::io::Write;
use std::path::PathBuf;

#[derive(Default)]
pub struct Notebook {
    cells: Vec<String>,
    /// Files this session created, which it may overwrite.
    saved_files: Vec<PathBuf>,
}

impl Notebook {
    /// Results become comments. A failed input becomes a comment too, so the program still runs.
    pub fn record_cell(&mut self, source: &str, result: &Result<Option<String>, String>) {
        let source = source.trim_end();
        self.cells.push(match result {
            Ok(None) => source.to_string(),
            Ok(Some(output)) if !source.contains(['\n', '#']) && !output.contains('\n') => {
                format!("{source}   # {output}")
            }
            Ok(Some(output)) => format!("{source}\n{}", comment_lines(output)),
            Err(message) => format!("{}\n{}", comment_lines(source), comment_lines(message)),
        });
    }

    /// Returns the message to show.
    pub fn save_to_file(&mut self, path: &str) -> Result<String, String> {
        let file_path = PathBuf::from(path);
        let is_ours = self.saved_files.contains(&file_path);
        let mut options = OpenOptions::new();
        options.write(true);
        if is_ours {
            options.create(true).truncate(true);
        } else {
            options.create_new(true);
        }
        let text = format!(
            "# Run with: lunarsolve {path}\n\n{}\n",
            self.cells.join("\n")
        );
        options
            .open(&file_path)
            .and_then(|mut file| file.write_all(text.as_bytes()))
            .map_err(|error| match error.kind() {
                std::io::ErrorKind::AlreadyExists => {
                    format!("{path} already exists, choose another name")
                }
                _ => format!("cannot save {path}: {error}"),
            })?;
        if !is_ours {
            self.saved_files.push(file_path);
        }
        Ok(format!("saved, run it with: lunarsolve {path}"))
    }
}

fn comment_lines(text: &str) -> String {
    text.lines()
        .map(|line| format!("# {line}"))
        .collect::<Vec<_>>()
        .join("\n")
}

/// Reads `save("play.math")`. Returns None if the source is something else.
pub fn parse_save_request(source: &str) -> Option<Result<&str, String>> {
    let call = source
        .trim()
        .strip_prefix("save")?
        .trim_start()
        .strip_prefix('(')?;
    let path = call
        .strip_suffix(')')
        .and_then(|argument| argument.trim().strip_prefix('"')?.strip_suffix('"'))
        .filter(|path| !path.is_empty() && !path.contains('"'));
    Some(path.ok_or_else(|| "write: save(\"play.math\")".to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_save_requests() {
        assert_eq!(
            parse_save_request("save(\"a b.math\")\n"),
            Some(Ok("a b.math"))
        );
        assert_eq!(parse_save_request("saved + 1"), None);
        assert_eq!(parse_save_request("1 + 1"), None);
        assert!(matches!(parse_save_request("save()"), Some(Err(_))));
        assert!(matches!(parse_save_request("save(x)"), Some(Err(_))));
    }

    #[test]
    fn writes_runnable_cells() {
        let mut notebook = Notebook::default();
        notebook.record_cell("unknown x", &Ok(None));
        notebook.record_cell("x + x", &Ok(Some("2*x".to_string())));
        notebook.record_cell("x*x # square", &Ok(Some("x^2".to_string())));
        notebook.record_cell("2x\n", &Err("write 2*x".to_string()));
        let expected = "unknown x\nx + x   # 2*x\nx*x # square\n# x^2\n# 2x\n# write 2*x";
        assert_eq!(notebook.cells.join("\n"), expected);
    }

    #[test]
    fn never_replaces_a_foreign_file() {
        let path = std::env::temp_dir().join(format!("notebook-{}.math", std::process::id()));
        let path_text = path.to_str().unwrap();
        let mut notebook = Notebook::default();
        notebook.save_to_file(path_text).unwrap();
        notebook.save_to_file(path_text).unwrap();
        let refusal = Notebook::default().save_to_file(path_text).unwrap_err();
        std::fs::remove_file(&path).unwrap();
        assert!(refusal.contains("already exists"), "{refusal}");
    }
}
