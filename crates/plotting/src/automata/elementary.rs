//! Elementary one-dimensional automata, like Wolfram's rule 30 and rule 110.

use lunarsolve_vm::rational::Rational;
use lunarsolve_kernels::signal::values::build_number_matrix;
use lunarsolve_vm::value::Value;

pub const DEFAULT_WIDTH: usize = 201;
pub const DEFAULT_STEPS: usize = 100;
const MAXIMUM_SIDE: usize = 2000;
const ALIVE_LEVEL: usize = 255;

/// Rows of cells, the first one with a single live cell in the middle. The cells beyond the
/// edges are dead. Bit `n` of the rule is the new cell for the neighbourhood `n` (left, self,
/// right, read as a 3 bit number).
pub fn compute_automaton_rows(rule: u8, width: usize, steps: usize) -> Vec<Vec<bool>> {
    let mut row = vec![false; width];
    row[width / 2] = true;
    let mut rows = Vec::with_capacity(steps);
    for _ in 0..steps {
        let next = (0..width)
            .map(|column| {
                let left = column > 0 && row[column - 1];
                let right = column + 1 < width && row[column + 1];
                let neighbourhood = usize::from(left) << 2 | usize::from(row[column]) << 1 | usize::from(right);
                rule >> neighbourhood & 1 == 1
            })
            .collect();
        rows.push(std::mem::replace(&mut row, next));
    }
    rows
}

fn read_whole_number(value: &Value, name: &str, minimum: usize, maximum: usize) -> Result<usize, String> {
    let Value::Number(number) = value else {
        return Err(format!("{name} must be a whole number, got {value}"));
    };
    number
        .to_index()
        .filter(|found| (minimum..=maximum).contains(found))
        .ok_or_else(|| format!("{name} must be a whole number from {minimum} to {maximum}, got {value}"))
}

/// (image matrix), live cells white (255) on black (0).
pub fn build_automaton_image(rule: &Value, width: &Value, steps: &Value) -> Result<Value, String> {
    let rule = read_whole_number(rule, "the rule", 0, 255)? as u8;
    let width = read_whole_number(width, "the width", 1, MAXIMUM_SIDE)?;
    let steps = read_whole_number(steps, "the steps", 1, MAXIMUM_SIDE)?;
    let rows = compute_automaton_rows(rule, width, steps)
        .into_iter()
        .map(|row| {
            row.into_iter()
                .map(|alive| Rational::from_count(if alive { ALIVE_LEVEL } else { 0 }))
                .collect()
        })
        .collect();
    Ok(Value::List(
        vec![Value::Symbol("image".into()), build_number_matrix(rows)].into(),
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn show_row(row: &[bool]) -> String {
        row.iter().map(|alive| if *alive { '#' } else { '.' }).collect()
    }

    #[test]
    fn rule_30_grows_from_one_cell() {
        let rows = compute_automaton_rows(30, 9, 4);
        let shown: Vec<String> = rows.iter().map(|row| show_row(row)).collect();
        assert_eq!(shown, ["....#....", "...###...", "..##..#..", ".##.####."]);
    }

    #[test]
    fn rule_90_draws_sierpinski() {
        let rows = compute_automaton_rows(90, 9, 3);
        assert_eq!(show_row(&rows[2]), "..#...#..");
    }
}
