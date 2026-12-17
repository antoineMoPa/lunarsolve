//! Turns source text into values.

use std::iter::Peekable;
use std::str::Chars;

use crate::error::Error;
use crate::rational::Rational;
use crate::value::Value;

/// The reader and the compiler recurse, so this limit protects the Rust stack.
const MAXIMUM_NESTING: usize = 200;

pub fn read_program(source: &str) -> Result<Vec<Value>, Error> {
    let mut reader = Reader {
        characters: source.chars().peekable(),
        line: 1,
        column: 1,
    };
    let mut expressions = Vec::new();
    loop {
        reader.skip_blanks();
        if reader.characters.peek().is_none() {
            return Ok(expressions);
        }
        expressions.push(reader.read_expression(0)?);
    }
}

struct Reader<'a> {
    characters: Peekable<Chars<'a>>,
    line: usize,
    column: usize,
}

impl Reader<'_> {
    fn take_character(&mut self) -> Option<char> {
        let character = self.characters.next()?;
        if character == '\n' {
            self.line += 1;
            self.column = 1;
        } else {
            self.column += 1;
        }
        Some(character)
    }

    /// Skips whitespace and `; comments`.
    fn skip_blanks(&mut self) {
        while let Some(&character) = self.characters.peek() {
            if character == ';' {
                while self.characters.peek().is_some_and(|&next| next != '\n') {
                    self.take_character();
                }
            } else if character.is_whitespace() {
                self.take_character();
            } else {
                return;
            }
        }
    }

    fn read_expression(&mut self, depth: usize) -> Result<Value, Error> {
        self.skip_blanks();
        let (line, column) = (self.line, self.column);
        let build_error = |message: String| Error::Read {
            line,
            column,
            message,
        };
        if depth > MAXIMUM_NESTING {
            return Err(build_error(format!(
                "more than {MAXIMUM_NESTING} nested expressions"
            )));
        }
        match self.characters.peek() {
            None => Err(Error::UnfinishedSource),
            Some(')') => Err(build_error("unexpected )".to_string())),
            Some('(') => {
                self.take_character();
                self.read_list_items(depth)
            }
            Some('\'') => {
                self.take_character();
                let quoted = self.read_expression(depth + 1)?;
                Ok(Value::List(
                    vec![Value::Symbol("quote".into()), quoted].into(),
                ))
            }
            Some('"') => {
                self.take_character();
                self.read_text()
            }
            Some(_) => parse_atom(&self.take_word()).map_err(build_error),
        }
    }

    fn read_list_items(&mut self, depth: usize) -> Result<Value, Error> {
        let mut items = Vec::new();
        loop {
            self.skip_blanks();
            if self.characters.peek() == Some(&')') {
                self.take_character();
                return Ok(Value::List(items.into()));
            }
            items.push(self.read_expression(depth + 1)?);
        }
    }

    /// Reads up to the closing quote. The escapes are `\n`, `\t`, `\r`, `\"` and `\\`.
    fn read_text(&mut self) -> Result<Value, Error> {
        let mut text = Vec::new();
        loop {
            let (line, column) = (self.line, self.column);
            match self.take_character().ok_or(Error::UnfinishedSource)? {
                '"' => return Ok(Value::Text(text.into())),
                '\\' => match self.take_character().ok_or(Error::UnfinishedSource)? {
                    'n' => text.push('\n'),
                    't' => text.push('\t'),
                    'r' => text.push('\r'),
                    escaped @ ('"' | '\\') => text.push(escaped),
                    other => {
                        let message = format!("unknown escape \\{other}");
                        return Err(Error::Read {
                            line,
                            column,
                            message,
                        });
                    }
                },
                character => text.push(character),
            }
        }
    }

    fn take_word(&mut self) -> String {
        let mut word = String::new();
        while let Some(&character) = self.characters.peek() {
            if character.is_whitespace() || matches!(character, '(' | ')' | '\'' | '"' | ';') {
                break;
            }
            word.push(character);
            self.take_character();
        }
        word
    }
}

fn parse_atom(word: &str) -> Result<Value, String> {
    let unsigned = word.strip_prefix('-').unwrap_or(word);
    if unsigned.starts_with(|first: char| first.is_ascii_digit()) {
        return Rational::parse_literal(word).map(Value::Number);
    }
    Ok(match word {
        "true" => Value::Boolean(true),
        "false" => Value::Boolean(false),
        "nothing" => Value::Nothing,
        _ => Value::Symbol(word.into()),
    })
}
