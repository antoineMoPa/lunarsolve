//! The start and the rule of a Game of Life. The page runs it on the graphics card.
//!
//! The world is a torus: the edges wrap around.

use serde_json::{json, Value as Json};

use lunarsolve_kernels::signal::media_files::encode_base64;
use lunarsolve_kernels::signal::values::read_number_matrix;
use lunarsolve_vm::value::Value;

pub const DEFAULT_RULE: &str = "B3/S23";
const MINIMUM_SIDE: usize = 64;
const MAXIMUM_SIDE: usize = 512;
const RANDOM_SIDE: usize = 128;
const GLIDER: [[u8; 3]; 3] = [[0, 1, 0], [0, 0, 1], [1, 1, 1]];

/// How many neighbours (0 to 8) make a cell be born, or survive.
#[derive(Debug, Clone, PartialEq)]
pub struct LifeRule {
    pub birth: Vec<u8>,
    pub survive: Vec<u8>,
}

impl LifeRule {
    /// Reads "B3/S23", in any case. A part can be empty, like "B2/S".
    pub fn read_text(text: &str) -> Result<LifeRule, String> {
        let describe = || format!("a rule looks like \"B3/S23\", got \"{text}\"");
        let upper = text.trim().to_uppercase();
        let (birth, survive) = upper.split_once('/').ok_or_else(describe)?;
        let read_counts = |part: &str, letter: char| -> Result<Vec<u8>, String> {
            let digits = part.strip_prefix(letter).ok_or_else(describe)?;
            let mut counts = Vec::new();
            for character in digits.chars() {
                let count = character.to_digit(10).filter(|count| *count <= 8).ok_or_else(describe)?;
                if !counts.contains(&(count as u8)) {
                    counts.push(count as u8);
                }
            }
            counts.sort_unstable();
            Ok(counts)
        };
        Ok(LifeRule { birth: read_counts(birth, 'B')?, survive: read_counts(survive, 'S')? })
    }

    pub fn write_text(&self) -> String {
        let join = |counts: &[u8]| counts.iter().map(u8::to_string).collect::<String>();
        format!("B{}/S{}", join(&self.birth), join(&self.survive))
    }
}

/// The cells at the start, as 0 or 1 row by row, or none for a random start.
#[derive(Debug, Clone, PartialEq)]
pub struct LifeStart {
    pub width: usize,
    pub height: usize,
    pub cells: Option<Vec<u8>>,
    pub rule: LifeRule,
}

/// Puts a picture in the middle of a world of at least 64x64 cells.
fn place_in_world(picture: &[Vec<u8>]) -> Result<(usize, usize, Vec<u8>), String> {
    let (height, width) = (picture.len(), picture[0].len());
    let side = (2 * width.max(height)).max(MINIMUM_SIDE);
    if side > MAXIMUM_SIDE {
        return Err(format!("the start is too big: at most {} cells on a side", MAXIMUM_SIDE / 2));
    }
    let mut cells = vec![0; side * side];
    let (top, left) = ((side - height) / 2, (side - width) / 2);
    for (row, line) in picture.iter().enumerate() {
        for (column, cell) in line.iter().enumerate() {
            cells[(top + row) * side + left + column] = *cell;
        }
    }
    Ok((side, side, cells))
}

/// Reads "glider", "random" or a matrix of 0 and 1.
pub fn read_start(start: &Value, rule: LifeRule) -> Result<LifeStart, String> {
    if let Value::Text(characters) = start {
        let name: String = characters.iter().collect();
        return match name.as_str() {
            "random" => Ok(LifeStart { width: RANDOM_SIDE, height: RANDOM_SIDE, cells: None, rule }),
            "glider" => {
                let picture: Vec<Vec<u8>> = GLIDER.iter().map(|row| row.to_vec()).collect();
                let (width, height, cells) = place_in_world(&picture)?;
                Ok(LifeStart { width, height, cells: Some(cells), rule })
            }
            _ => Err(format!("the start is \"glider\", \"random\" or a matrix of 0 and 1, not \"{name}\"")),
        };
    }
    let matrix = read_number_matrix(start)
        .map_err(|_| "the start is \"glider\", \"random\" or a matrix of 0 and 1".to_string())?;
    let picture = matrix
        .iter()
        .map(|row| {
            row.iter()
                .map(|number| match number.to_index() {
                    Some(0) => Ok(0),
                    Some(1) => Ok(1),
                    _ => Err(format!("the start has only 0 and 1, got {number}")),
                })
                .collect::<Result<Vec<u8>, String>>()
        })
        .collect::<Result<Vec<_>, _>>()?;
    let (width, height, cells) = place_in_world(&picture)?;
    Ok(LifeStart { width, height, cells: Some(cells), rule })
}

fn read_rule(rule: &Value) -> Result<LifeRule, String> {
    match rule {
        Value::Text(characters) => LifeRule::read_text(&characters.iter().collect::<String>()),
        other => Err(format!("a rule looks like \"B3/S23\", got {other}")),
    }
}

/// (life start rule): the value that `life` returns. Fails now if the arguments are wrong.
pub fn check_life(start: &Value, rule: &Value) -> Result<Value, String> {
    read_start(start, read_rule(rule)?)?;
    Ok(Value::List(vec![Value::Symbol("life".into()), start.clone(), rule.clone()].into()))
}

impl LifeStart {
    /// Reads (life start rule).
    pub fn read_value(value: &Value) -> Result<LifeStart, String> {
        let Value::List(items) = value else {
            return Err(format!("unknown output {value}"));
        };
        match &items.copy_to_vec()[..] {
            [Value::Symbol(kind), start, rule] if &**kind == "life" => read_start(start, read_rule(rule)?),
            _ => Err(format!("unknown output {value}")),
        }
    }

    pub fn describe_as_text(&self) -> String {
        format!("life {}x{} ({})", self.width, self.height, self.rule.write_text())
    }

    /// What engine_client.ts reads. `cells` is base64, one byte (0 or 1) per cell, or null.
    pub fn describe_as_json(&self) -> Json {
        json!({
            "kind": "life", "width": self.width, "height": self.height,
            "rule": self.rule.write_text(), "birth": self.rule.birth, "survive": self.rule.survive,
            "cells": self.cells.as_ref().map(|cells| encode_base64(cells)),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_rule_text() {
        let rule = LifeRule::read_text("b36/s23").unwrap();
        assert_eq!((rule.birth, rule.survive), (vec![3, 6], vec![2, 3]));
        assert!(LifeRule::read_text("B9/S1").is_err());
        assert!(LifeRule::read_text("hello").is_err());
    }
}
