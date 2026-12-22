//! Tables of text, like CSV files and cells copied from a spreadsheet, as lists of rows.
//!
//!   (parse-table text)   rows of numbers, texts, and nothing for blank cells
//!   (load-table path)    the same from a file. Not in the browser
//!
//! The first line tells what separates the cells: a tab, a semicolon or a comma. Numbers stay
//! exact: 0.1 is 1/10. "$1,200.50", "12%" and "(300)" are numbers too, as spreadsheets print them.

use crate::signal::values::{build_vector, expect_text};
use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

pub static NATIVES: [NativeFunction; 2] = [
    NativeFunction { name: "parse-table", call: |a| parse_table_value(a) },
    NativeFunction { name: "load-table", call: |a| load_table_value(a) },
];

/// Larger files would freeze the sheet.
const MAXIMUM_CELLS: usize = 1_000_000;

fn parse_table_value(arguments: &[Value]) -> Result<Value, String> {
    let [text] = arguments else {
        return Err("parse-table: expects a text".to_string());
    };
    build_table(&expect_text(text)?)
}

fn load_table_value(arguments: &[Value]) -> Result<Value, String> {
    let [Value::Text(path)] = arguments else {
        return Err("load_table expects a path, like \"sales.csv\"".to_string());
    };
    build_table(&read_text_file(&path.iter().collect::<String>())?).map_err(|error| format!("load_table: {error}"))
}

#[cfg(not(target_arch = "wasm32"))]
fn read_text_file(path: &str) -> Result<String, String> {
    let bytes = std::fs::read(path).map_err(|error| format!("load_table cannot open {path}: {error}"))?;
    String::from_utf8(bytes).map_err(|_| format!("load_table cannot read {path}: it is not UTF-8 text. Save it as CSV"))
}

#[cfg(target_arch = "wasm32")]
fn read_text_file(_path: &str) -> Result<String, String> {
    Err("load_table cannot open files in the browser. Paste the cells into the sheet instead".to_string())
}

fn build_table(text: &str) -> Result<Value, String> {
    let rows = split_table(text)?;
    if rows.is_empty() {
        return Err("the table is empty".to_string());
    }
    Ok(build_vector(rows.into_iter().map(|row| build_vector(row.iter().map(|cell| read_cell(cell)).collect())).collect()))
}

/// The separator that the first line holds most often, outside quotes.
fn find_separator(text: &str) -> char {
    let mut is_quoted = false;
    let mut counts = [('\t', 0), (';', 0), (',', 0)];
    for character in text.chars() {
        match character {
            '"' => is_quoted = !is_quoted,
            '\n' if !is_quoted => break,
            _ if !is_quoted => {
                if let Some(found) = counts.iter_mut().find(|(separator, _)| *separator == character) {
                    found.1 += 1;
                }
            }
            _ => {}
        }
    }
    // A tab wins over commas, which can stand inside the cells of a spreadsheet.
    if counts[0].1 > 0 {
        '\t'
    } else if counts[1].1 > counts[2].1 {
        ';'
    } else {
        ','
    }
}

/// Cells may stand in quotes, with "" for a quote, and then hold separators and new lines.
fn split_table(text: &str) -> Result<Vec<Vec<String>>, String> {
    let text = text.trim_start_matches('\u{feff}');
    let separator = find_separator(text);
    let mut rows = Vec::new();
    let mut row: Vec<String> = Vec::new();
    let mut cell = String::new();
    let mut is_quoted = false;
    let mut count = 0;
    let mut characters = text.chars().peekable();
    while let Some(character) = characters.next() {
        if is_quoted {
            if character != '"' {
                cell.push(character);
            } else if characters.peek() == Some(&'"') {
                characters.next();
                cell.push('"');
            } else {
                is_quoted = false;
            }
        } else if character == '"' && cell.trim().is_empty() {
            cell.clear();
            is_quoted = true;
        } else if character == separator || character == '\n' {
            row.push(std::mem::take(&mut cell));
            count += 1;
            if count > MAXIMUM_CELLS {
                return Err("the table has more than a million cells".to_string());
            }
            if character == '\n' {
                add_row(&mut rows, std::mem::take(&mut row));
            }
        } else if character != '\r' {
            cell.push(character);
        }
    }
    if is_quoted {
        return Err("a \" is never closed".to_string());
    }
    row.push(cell);
    add_row(&mut rows, row);
    Ok(rows)
}

/// Empty lines are not rows.
fn add_row(rows: &mut Vec<Vec<String>>, row: Vec<String>) {
    if row.iter().any(|cell| !cell.trim().is_empty()) {
        rows.push(row);
    }
}

fn read_cell(text: &str) -> Value {
    let text = text.trim();
    if text.is_empty() {
        return Value::Nothing;
    }
    read_number(text).map_or_else(|| Value::build_text(text), Value::Number)
}

/// 12, -1.5, 2e6, 1,200.50, $30, 12% and (300), which means -300.
fn read_number(text: &str) -> Option<Rational> {
    if let Some(inside) = text.strip_prefix('(').and_then(|rest| rest.strip_suffix(')')) {
        return read_number(inside).filter(|_| !inside.starts_with(['-', '('])).map(|number| number.negate_number());
    }
    let (is_negative, rest) = match text.strip_prefix(['-', '\u{2212}']) {
        Some(rest) => (true, rest),
        None => (false, text.strip_prefix('+').unwrap_or(text)),
    };
    let rest = rest.strip_prefix(['$', '€', '£']).unwrap_or(rest).trim_start();
    let (rest, is_percentage) = match rest.strip_suffix('%') {
        Some(rest) => (rest.trim_end(), true),
        None => (rest, false),
    };
    let (mantissa, exponent) = match rest.split_once(['e', 'E']) {
        Some((mantissa, exponent)) => (mantissa, exponent.parse::<i32>().ok().filter(|power| power.abs() <= 300)?),
        None => (rest, 0),
    };
    let (whole, decimals) = mantissa.split_once('.').unwrap_or((mantissa, ""));
    let whole = join_thousands(whole)?;
    let is_digits = |digits: &str| digits.bytes().all(|byte| byte.is_ascii_digit());
    if whole.len() + decimals.len() == 0 || !is_digits(&whole) || !is_digits(decimals) {
        return None;
    }
    let power = exponent - decimals.len() as i32 - if is_percentage { 2 } else { 0 };
    let digits = format!("{whole}{decimals}{}", "0".repeat(power.max(0) as usize));
    let number = Rational::parse_literal(&format!("{digits}/1{}", "0".repeat((-power).max(0) as usize))).ok()?;
    Some(if is_negative { number.negate_number() } else { number })
}

/// "1,200,000" -> "1200000". Commas anywhere else are not a number: "1,2".
fn join_thousands(whole: &str) -> Option<String> {
    let mut groups = whole.split(',');
    let first = groups.next()?;
    let mut joined = first.to_string();
    for group in groups {
        if first.is_empty() || first.len() > 3 || group.len() != 3 {
            return None;
        }
        joined.push_str(group);
    }
    Some(joined)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn describe(text: &str) -> String {
        build_table(text).map_or_else(|error| error, |table| table.to_string())
    }

    #[test]
    fn reads_the_numbers_that_spreadsheets_print() {
        for (text, expected) in [
            ("12", "12"), ("-1.5", "-3/2"), (".5", "1/2"), ("2e3", "2000"), ("25e-1", "5/2"), ("$1,200.50", "2401/2"),
            ("-€3", "-3"), ("12%", "3/25"), ("(300)", "-300"), ("1,234,567", "1234567"),
        ] {
            assert_eq!(read_number(text).map(|number| number.to_string()), Some(expected.to_string()), "{text}");
        }
        for text in ["1,2", "1.2.3", "2021-05-01", "e5", "-", "%", "$", "12a", "(-3)", "nan", "1 200"] {
            assert!(read_number(text).is_none(), "{text}");
        }
    }

    #[test]
    fn splits_rows_and_cells() {
        assert_eq!(describe("a,b\r\n1,\"x, \"\"y\"\"\"\r\n\r\n,3\n"), describe("a;b\n1;\"x, \"\"y\"\"\"\n;3"));
        assert_eq!(describe("a\tb\n1,200\t2"), "([] ([] \"a\" \"b\") ([] 1200 2))");
        assert_eq!(describe("\u{feff}1,,3"), "([] ([] 1 nothing 3))");
        assert_eq!(describe("\n\n"), "the table is empty");
        assert_eq!(describe("a,\"b"), "a \" is never closed");
    }
}
