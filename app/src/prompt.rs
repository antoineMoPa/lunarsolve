//! The interactive prompts, with line editing and history.

use std::cell::RefCell;
use std::path::PathBuf;

use rustyline::completion::Completer;
use rustyline::error::ReadlineError;
use rustyline::highlight::Highlighter;
use rustyline::hint::Hinter;
use rustyline::history::DefaultHistory;
use rustyline::validate::{ValidationContext, ValidationResult, Validator};
use rustyline::{Cmd, Config, Editor, Event, Helper, KeyCode, KeyEvent, Modifiers};

/// A language that a prompt can run.
pub trait Interpreter {
    /// True while the text stops in the middle of something. Enter then starts a new line.
    fn needs_more_lines(&mut self, source: &str) -> bool;

    /// Returns the text to show, if any.
    fn run_source(&mut self, source: &str) -> Option<String>;
}

struct PromptHelper<I> {
    /// The editor only lends the helper immutably.
    interpreter: RefCell<I>,
}

impl<I: Interpreter> Validator for PromptHelper<I> {
    fn validate(&self, context: &mut ValidationContext) -> rustyline::Result<ValidationResult> {
        let needs_more = self
            .interpreter
            .borrow_mut()
            .needs_more_lines(context.input());
        Ok(if needs_more {
            ValidationResult::Incomplete
        } else {
            ValidationResult::Valid(None)
        })
    }
}

impl<I: Interpreter> Helper for PromptHelper<I> {}
impl<I: Interpreter> Highlighter for PromptHelper<I> {}
impl<I: Interpreter> Completer for PromptHelper<I> {
    type Candidate = String;
}
impl<I: Interpreter> Hinter for PromptHelper<I> {
    type Hint = String;
}

/// Runs until Ctrl-D. Ctrl-C drops the current line.
pub fn run_prompt(
    prompt: &str,
    history_file: &str,
    interpreter: impl Interpreter,
) -> rustyline::Result<()> {
    let config = Config::builder().auto_add_history(true).build();
    let mut editor: Editor<PromptHelper<_>, DefaultHistory> = Editor::with_config(config)?;
    editor.set_helper(Some(PromptHelper {
        interpreter: RefCell::new(interpreter),
    }));
    bind_newline_keys(&mut editor);

    let history_path = std::env::home_dir().map(|home: PathBuf| home.join(history_file));
    if let Some(path) = &history_path {
        // The file does not exist the first time.
        let _ = editor.load_history(path);
    }
    loop {
        match editor.readline(prompt) {
            Ok(source) => {
                // Saved now, because Ctrl-C during a long calculation ends the program.
                if let Some(path) = &history_path {
                    if let Err(error) = editor.append_history(path) {
                        eprintln!("cannot save the history: {error}");
                    }
                }
                let output = editor
                    .helper()
                    .and_then(|helper| helper.interpreter.borrow_mut().run_source(&source));
                if let Some(output) = output {
                    println!("{output}");
                }
            }
            Err(ReadlineError::Interrupted) => {}
            Err(ReadlineError::Eof) => return Ok(()),
            Err(error) => return Err(error),
        }
    }
}

/// Terminals have no common code for Shift+Enter. Many send ESC [ 13 ; 2 u, which rustyline
/// reports as an unknown sequence, and some send Alt+Enter or Ctrl-J instead.
fn bind_newline_keys<H: Helper>(editor: &mut Editor<H, DefaultHistory>) {
    for key in [
        KeyEvent(KeyCode::UnknownEscSeq, Modifiers::NONE),
        KeyEvent(KeyCode::Enter, Modifiers::ALT),
        KeyEvent(KeyCode::Char('M'), Modifiers::CTRL_ALT),
        KeyEvent(KeyCode::Char('J'), Modifiers::CTRL),
    ] {
        editor.bind_sequence(Event::from(key), Cmd::Newline);
    }
}
