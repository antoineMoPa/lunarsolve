//! Packed vectors of decimals (Value::Floats): waves, samples, noise. Lisp builds domains on top
//! (modulation, scopes, quantum sampling); nothing here knows a domain.
//!
//!   (floats 1 2 3) or (floats [1, 2, 3])     a vector of decimals
//!   (floats-range start step count)          start, start + step, ...
//!   (floats-map formula '(x y) xs ys)        the formula of x and y at each index, compiled once
//!   (floats-add a b) ...                     item by item; a number spreads over the vector
//!   (random-floats count seed)               uniform in [0, 1). No seed: a new one each call.
//!   (floats-interpolate table positions)     the table read at fractional positions, linear
//!                                            between items, wrapping around at the end
//!   (floats-sum-groups floats size)          the sum of each run of size items
//!   (floats-min-position floats)             the position of the smallest item
//!   (floats-round floats digits)             rounded to that many significant digits
//!   (floats-select xs positions)             the items of xs at those positions (a gather)
//!   (floats-histogram xs edges)              how many xs fall in [edge i, edge i+1), per bin
//!   (floats-cumsum floats)                   the running sums
//!   (floats-find-positions xs edges)         for each x, how many of the rising edges are <= x
//!   (gamma-floats count shape seed)          random numbers of the gamma distribution, scale 1
//!   (floats-get-decimal floats index digits) the item at full precision (17 significant digits),
//!                                            printed with that many digits. nothing when not finite
//!
//! Formulas of floats-map may also call floor, and atan2(y, x): the angle of the point (x, y).

use std::rc::Rc;

use crate::numeric::{FloatFunction, NumericFunction};
use crate::random::RandomNumbers;
use crate::signal::values::{build_vector, read_items, round_to_rational};
use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

pub static NATIVES: [NativeFunction; 29] = [
    NativeFunction { name: "floats", call: build_floats },
    NativeFunction { name: "is-floats", call: |a| Ok(Value::Boolean(matches!(a, [Value::Floats(_)]))) },
    NativeFunction { name: "floats-to-list", call: convert_floats_to_vector },
    NativeFunction { name: "floats-count", call: |a| with_one(a, "floats-count", |f| Ok(count_value(f.len()))) },
    NativeFunction { name: "floats-get", call: get_float_at },
    NativeFunction { name: "floats-get-decimal", call: get_precise_float_at },
    NativeFunction { name: "floats-range", call: build_float_range },
    NativeFunction { name: "floats-slice", call: slice_floats },
    NativeFunction { name: "floats-pick", call: pick_every_nth_float },
    NativeFunction { name: "floats-join", call: join_floats },
    NativeFunction { name: "floats-add", call: |a| combine_floats(a, "floats-add", |x, y| x + y) },
    NativeFunction { name: "floats-subtract", call: |a| combine_floats(a, "floats-subtract", |x, y| x - y) },
    NativeFunction { name: "floats-multiply", call: |a| combine_floats(a, "floats-multiply", |x, y| x * y) },
    NativeFunction { name: "floats-divide", call: |a| combine_floats(a, "floats-divide", |x, y| x / y) },
    NativeFunction { name: "floats-map", call: map_formula_over_floats },
    NativeFunction { name: "floats-select", call: select_floats_at_positions },
    NativeFunction { name: "floats-histogram", call: count_floats_in_bins },
    NativeFunction { name: "floats-sum", call: |a| with_one(a, "floats-sum", |f| Ok(float_value(f.iter().sum()))) },
    NativeFunction { name: "floats-min", call: |a| with_one(a, "floats-min", |f| Ok(float_value(f.iter().copied().fold(f64::INFINITY, f64::min)))) },
    NativeFunction { name: "floats-max", call: |a| with_one(a, "floats-max", |f| Ok(float_value(f.iter().copied().fold(f64::NEG_INFINITY, f64::max)))) },
    NativeFunction { name: "random-floats", call: |a| build_random_floats(a, "random-floats", RandomNumbers::next_unit) },
    NativeFunction { name: "gaussian-floats", call: |a| build_random_floats(a, "gaussian-floats", draw_gaussian) },
    NativeFunction { name: "floats-interpolate", call: interpolate_floats_periodically },
    NativeFunction { name: "floats-sum-groups", call: sum_float_groups },
    NativeFunction { name: "floats-min-position", call: find_smallest_float_position },
    NativeFunction { name: "floats-round", call: round_floats_to_digits },
    NativeFunction { name: "floats-cumsum", call: |a| with_one(a, "floats-cumsum", |f| Ok(build_floats_value(add_up_floats(f)))) },
    NativeFunction { name: "floats-find-positions", call: find_positions_between_edges },
    NativeFunction { name: "gamma-floats", call: build_gamma_floats },
];

/// Generic float functions for formulas, for `numeric::register_float_functions`.
pub static FLOAT_FUNCTIONS: [FloatFunction; 2] =
    [FloatFunction::One("floor", f64::floor), FloatFunction::Two("atan2", f64::atan2)];

/// The numbers of a value: floats, a number, or a list (math vector or plain) of numbers or of
/// floats, joined end to end.
pub fn read_floats(value: &Value) -> Result<Rc<[f64]>, String> {
    match value {
        Value::Floats(numbers) => Ok(numbers.clone()),
        Value::Number(number) => Ok(Rc::new([number.to_float()])),
        Value::List(list) => {
            let items = read_items(value, "numbers").unwrap_or_else(|_| list.copy_to_vec());
            let mut numbers = Vec::with_capacity(items.len());
            for item in &items {
                match item {
                    Value::Number(number) => numbers.push(number.to_float()),
                    Value::Floats(floats) => numbers.extend_from_slice(floats),
                    other => return Err(format!("expected numbers, got {other} in the list")),
                }
            }
            Ok(numbers.into())
        }
        other => Err(format!("expected floats or numbers, got {other}")),
    }
}

pub fn build_floats_value(numbers: Vec<f64>) -> Value {
    Value::Floats(numbers.into())
}

fn build_floats(arguments: &[Value]) -> Result<Value, String> {
    let mut all = Vec::new();
    for argument in arguments {
        all.extend_from_slice(&read_floats(argument).map_err(|e| format!("floats: {e}"))?);
    }
    Ok(build_floats_value(all))
}

fn with_one(
    arguments: &[Value],
    name: &str,
    compute: impl Fn(&[f64]) -> Result<Value, String>,
) -> Result<Value, String> {
    let [value] = arguments else {
        return Err(format!("{name}: expects 1 argument, got {}", arguments.len()));
    };
    compute(&read_floats(value).map_err(|e| format!("{name}: {e}"))?)
}

/// Whole numbers stay exact; the rest is rounded to 1e-9 and prints as a decimal.
fn float_value(number: f64) -> Value {
    Value::Number(round_to_rational(number))
}

fn count_value(count: usize) -> Value {
    Value::Number(lunarsolve_vm::rational::Rational::from_count(count))
}

fn read_index(value: &Value, name: &str) -> Result<usize, String> {
    match value {
        Value::Number(number) => number
            .to_index()
            .ok_or_else(|| format!("{name}: expected a position from 0, got {value}")),
        other => Err(format!("{name}: expected a whole number, got {other}")),
    }
}

fn read_float(value: &Value, name: &str) -> Result<f64, String> {
    match value {
        Value::Number(number) => Ok(number.to_float()),
        other => Err(format!("{name}: expected a number, got {other}")),
    }
}

fn convert_floats_to_vector(arguments: &[Value]) -> Result<Value, String> {
    with_one(arguments, "floats-to-list", |numbers| {
        Ok(build_vector(numbers.iter().map(|n| float_value(*n)).collect()))
    })
}

fn get_float_at(arguments: &[Value]) -> Result<Value, String> {
    let [floats, index] = arguments else {
        return Err("floats-get: expects floats and a position".to_string());
    };
    let numbers = read_floats(floats)?;
    let index = read_index(index, "floats-get")?;
    let number = numbers.get(index).ok_or("floats-get: the position is past the end")?;
    Ok(float_value(*number))
}

/// (floats-get-decimal floats index digits): floats-get rounds to 1e-9; this keeps 17 significant
/// digits, so numeric methods can read tiny values and steps. Whole numbers stay exact.
fn get_precise_float_at(arguments: &[Value]) -> Result<Value, String> {
    let [floats, index, digits] = arguments else {
        return Err("floats-get-decimal: expects floats, a position and digits".to_string());
    };
    let numbers = read_floats(floats)?;
    let index = read_index(index, "floats-get-decimal")?;
    let digits = read_index(digits, "floats-get-decimal")?.clamp(1, 17) as u8;
    let number = *numbers.get(index).ok_or("floats-get-decimal: the position is past the end")?;
    if !number.is_finite() {
        return Ok(Value::Nothing);
    }
    let rational = lunarsolve_vm::rational::Rational::parse_literal(&format_float_exactly(number))?;
    Ok(Value::Number(if rational.get_denominator() == lunarsolve_vm::rational::Rational::ONE {
        rational
    } else {
        rational.mark_approximate(digits)
    }))
}

/// The float as a plain decimal text with 17 significant digits, like `-0.00012345678901234567`.
fn format_float_exactly(number: f64) -> String {
    let text = format!("{:.16e}", number);
    let (mantissa, exponent) = text.split_once('e').unwrap_or((&text, "0"));
    let exponent: i32 = exponent.parse().unwrap_or(0);
    let is_negative = mantissa.starts_with('-');
    let digits: String = mantissa.chars().filter(|c| c.is_ascii_digit()).collect();
    let point = exponent + 1;
    let unsigned = if point <= 0 {
        format!("0.{}{}", "0".repeat((-point) as usize), digits)
    } else if point as usize >= digits.len() {
        format!("{}{}", digits, "0".repeat(point as usize - digits.len()))
    } else {
        format!("{}.{}", &digits[..point as usize], &digits[point as usize..])
    };
    if is_negative { format!("-{unsigned}") } else { unsigned }
}

fn build_float_range(arguments: &[Value]) -> Result<Value, String> {
    let [start, step, count] = arguments else {
        return Err("floats-range: expects a start, a step and a count".to_string());
    };
    let (start, step) = (read_float(start, "floats-range")?, read_float(step, "floats-range")?);
    let count = read_index(count, "floats-range")?;
    Ok(build_floats_value((0..count).map(|index| start + step * index as f64).collect()))
}

fn slice_floats(arguments: &[Value]) -> Result<Value, String> {
    let [floats, start, end] = arguments else {
        return Err("floats-slice: expects floats, a start and an end".to_string());
    };
    let numbers = read_floats(floats)?;
    let range = read_index(start, "floats-slice")?..read_index(end, "floats-slice")?;
    let slice = numbers.get(range).ok_or("floats-slice: the range is not in the floats")?;
    Ok(Value::Floats(slice.into()))
}

/// (floats-pick floats start step): items start, start + step, ... Samples one point per symbol.
fn pick_every_nth_float(arguments: &[Value]) -> Result<Value, String> {
    let [floats, start, step] = arguments else {
        return Err("floats-pick: expects floats, a start and a step".to_string());
    };
    let numbers = read_floats(floats)?;
    let start = read_index(start, "floats-pick")?;
    let step = read_index(step, "floats-pick")?.max(1);
    Ok(build_floats_value(numbers.iter().skip(start).step_by(step).copied().collect()))
}

fn join_floats(arguments: &[Value]) -> Result<Value, String> {
    build_floats(arguments).map_err(|e| e.replacen("floats:", "floats-join:", 1))
}

/// Item by item. A single number spreads over the other side.
fn combine_floats(arguments: &[Value], name: &str, combine: fn(f64, f64) -> f64) -> Result<Value, String> {
    let [left, right] = arguments else {
        return Err(format!("{name}: expects 2 arguments, got {}", arguments.len()));
    };
    let (left, right) = (read_floats(left)?, read_floats(right)?);
    let numbers = match (left.len(), right.len()) {
        (1, _) => right.iter().map(|y| combine(left[0], *y)).collect(),
        (_, 1) => left.iter().map(|x| combine(*x, right[0])).collect(),
        (a, b) if a == b => left.iter().zip(right.iter()).map(|(x, y)| combine(*x, *y)).collect(),
        (a, b) => return Err(format!("{name}: the lengths differ ({a} and {b})")),
    };
    Ok(build_floats_value(numbers))
}

/// (floats-map formula names floats...): one list of floats per name, all the same length.
/// A name may be a symbol alone when there is one vector.
fn map_formula_over_floats(arguments: &[Value]) -> Result<Value, String> {
    let [formula, names, vectors @ ..] = arguments else {
        return Err("floats-map: expects a formula, names and floats".to_string());
    };
    let names: Vec<Rc<str>> = match names {
        Value::Symbol(name) => vec![name.clone()],
        Value::List(list) => list
            .copy_to_vec()
            .iter()
            .map(|name| match name {
                Value::Symbol(name) => Ok(name.clone()),
                other => Err(format!("floats-map: expected names, got {other}")),
            })
            .collect::<Result<_, _>>()?,
        other => return Err(format!("floats-map: expected names, got {other}")),
    };
    if names.len() != vectors.len() {
        return Err(format!("floats-map: {} names for {} vectors", names.len(), vectors.len()));
    }
    let vectors: Vec<Rc<[f64]>> = vectors.iter().map(read_floats).collect::<Result<_, _>>()?;
    let length = vectors.iter().map(|v| v.len()).max().unwrap_or(0);
    if vectors.iter().any(|v| v.len() != length && v.len() != 1) {
        return Err("floats-map: the vectors differ in length".to_string());
    }
    let mut function = NumericFunction::compile_formula(formula, &names)
        .map_err(|e| format!("floats-map: {e}"))?;
    let mut point = vec![0.0; names.len()];
    let numbers = (0..length)
        .map(|index| {
            for (slot, vector) in point.iter_mut().zip(&vectors) {
                *slot = if vector.len() == 1 { vector[0] } else { vector[index] };
            }
            function.evaluate_at(&point)
        })
        .collect();
    Ok(build_floats_value(numbers))
}

/// (floats-select floats positions): item i is floats[positions[i]], positions from 0.
fn select_floats_at_positions(arguments: &[Value]) -> Result<Value, String> {
    let [floats, positions] = arguments else {
        return Err("floats-select: expects floats and positions".to_string());
    };
    let (numbers, positions) = (read_floats(floats)?, read_floats(positions)?);
    let selected = positions
        .iter()
        .map(|position| {
            let index = *position as usize;
            match numbers.get(index) {
                Some(number) if position.fract() == 0.0 && *position >= 0.0 => Ok(*number),
                _ => Err(format!("floats-select: no item at position {position} of {}", numbers.len())),
            }
        })
        .collect::<Result<Vec<_>, _>>()?;
    Ok(build_floats_value(selected))
}

/// (floats-histogram floats edges): with n + 1 rising edges, n counts. A number lands in bin i
/// when edge i <= number < edge i+1; numbers outside every bin are not counted.
fn count_floats_in_bins(arguments: &[Value]) -> Result<Value, String> {
    let [floats, edges] = arguments else {
        return Err("floats-histogram: expects floats and edges".to_string());
    };
    let (numbers, edges) = (read_floats(floats)?, read_floats(edges)?);
    if edges.len() < 2 || edges.windows(2).any(|pair| !(pair[0] <= pair[1])) {
        return Err("floats-histogram: expects at least 2 edges, from low to high".to_string());
    }
    let mut counts = vec![0.0; edges.len() - 1];
    for number in numbers.iter() {
        // The first edge above the number closes its bin.
        let above = edges.partition_point(|edge| edge <= number);
        if above > 0 && above < edges.len() {
            counts[above - 1] += 1.0;
        }
    }
    Ok(build_floats_value(counts))
}

fn add_up_floats(numbers: &[f64]) -> Vec<f64> {
    let mut total = 0.0;
    numbers.iter().map(|number| { total += number; total }).collect()
}

/// (floats-find-positions floats edges): with edges 1 2 3, the number 2.5 gives 2.
fn find_positions_between_edges(arguments: &[Value]) -> Result<Value, String> {
    let [floats, edges] = arguments else {
        return Err("floats-find-positions: expects floats and edges".to_string());
    };
    let (numbers, edges) = (read_floats(floats)?, read_floats(edges)?);
    if edges.windows(2).any(|pair| !(pair[0] <= pair[1])) {
        return Err("floats-find-positions: expects edges from low to high".to_string());
    }
    Ok(build_floats_value(
        numbers.iter().map(|number| edges.partition_point(|edge| edge <= number) as f64).collect(),
    ))
}

/// Marsaglia and Tsang: a cube of a normal number, kept or drawn again. Shapes below 1 go through
/// shape + 1.
fn draw_gamma(random: &mut RandomNumbers, shape: f64) -> f64 {
    if shape < 1.0 {
        let share = random.next_unit().max(f64::MIN_POSITIVE);
        return draw_gamma(random, shape + 1.0) * share.powf(1.0 / shape);
    }
    let d = shape - 1.0 / 3.0;
    let c = 1.0 / (9.0 * d).sqrt();
    loop {
        let normal = draw_gaussian(random);
        let cube = (1.0 + c * normal).powi(3);
        if cube <= 0.0 {
            continue;
        }
        let share = random.next_unit().max(f64::MIN_POSITIVE);
        if share.ln() < 0.5 * normal * normal + d - d * cube + d * cube.ln() {
            return d * cube;
        }
    }
}

fn build_gamma_floats(arguments: &[Value]) -> Result<Value, String> {
    let [count, shape, seed] = arguments else {
        return Err("gamma-floats: expects a count, a shape and a seed or nothing".to_string());
    };
    let shape = read_float(shape, "gamma-floats")?;
    if !(shape > 0.0 && shape.is_finite()) {
        return Err("gamma-floats: expects a shape above 0".to_string());
    }
    let count = read_index(count, "gamma-floats")?;
    let mut random = match seed {
        Value::Nothing => RandomNumbers::start_new(),
        seed => RandomNumbers::start_with_seed(read_index(seed, "gamma-floats")? as u64 + 1),
    };
    Ok(build_floats_value((0..count).map(|_| draw_gamma(&mut random, shape)).collect()))
}

/// Box–Muller: a normal number with mean 0 and deviation 1.
fn draw_gaussian(random: &mut RandomNumbers) -> f64 {
    let first = random.next_unit().max(f64::MIN_POSITIVE);
    let second = random.next_unit();
    (-2.0 * first.ln()).sqrt() * (std::f64::consts::TAU * second).cos()
}

/// (random-floats count seed): the same seed gives the same numbers. Without one, each call differs.
fn build_random_floats(
    arguments: &[Value],
    name: &str,
    draw: fn(&mut RandomNumbers) -> f64,
) -> Result<Value, String> {
    let (count, seed) = match arguments {
        [count] => (count, None),
        [count, Value::Nothing] => (count, None),
        [count, seed] => (count, Some(read_index(seed, name)?)),
        _ => return Err(format!("{name}: expects a count and an optional seed")),
    };
    let count = read_index(count, name)?;
    let mut random = match seed {
        Some(seed) => RandomNumbers::start_with_seed(seed as u64 + 1),
        None => RandomNumbers::start_new(),
    };
    Ok(build_floats_value((0..count).map(|_| draw(&mut random)).collect()))
}

/// (floats-interpolate table positions): position 2.5 is halfway between items 2 and 3. Past the
/// end, the table starts over, so a period of samples plays again and again.
fn interpolate_floats_periodically(arguments: &[Value]) -> Result<Value, String> {
    let [table, positions] = arguments else {
        return Err("floats-interpolate: expects a table and positions".to_string());
    };
    let (table, positions) = (read_floats(table)?, read_floats(positions)?);
    if table.is_empty() {
        return Err("floats-interpolate: the table is empty".to_string());
    }
    let length = table.len();
    let numbers = positions
        .iter()
        .map(|position| {
            let position = position.rem_euclid(length as f64);
            let low = position.floor() as usize % length;
            let fraction = position - position.floor();
            table[low] * (1.0 - fraction) + table[(low + 1) % length] * fraction
        })
        .collect();
    Ok(build_floats_value(numbers))
}

/// (floats-sum-groups floats size): sums of items 0..size, size..2*size, ... An incomplete last
/// group is left out.
fn sum_float_groups(arguments: &[Value]) -> Result<Value, String> {
    let [floats, size] = arguments else {
        return Err("floats-sum-groups: expects floats and a group size".to_string());
    };
    let numbers = read_floats(floats)?;
    let size = read_index(size, "floats-sum-groups")?.max(1);
    Ok(build_floats_value(numbers.chunks_exact(size).map(|group| group.iter().sum()).collect()))
}

fn find_smallest_float_position(arguments: &[Value]) -> Result<Value, String> {
    with_one(arguments, "floats-min-position", |numbers| {
        let position = (0..numbers.len())
            .min_by(|a, b| numbers[*a].total_cmp(&numbers[*b]))
            .ok_or("floats-min-position: the floats are empty")?;
        Ok(count_value(position))
    })
}

/// (floats-round floats digits): 7 digits keep pictures exact enough and their JSON short.
fn round_floats_to_digits(arguments: &[Value]) -> Result<Value, String> {
    let [floats, digits] = arguments else {
        return Err("floats-round: expects floats and a number of digits".to_string());
    };
    let numbers = read_floats(floats)?;
    let digits = read_index(digits, "floats-round")?.clamp(1, 17);
    let rounded = numbers
        .iter()
        .map(|number| if number.is_finite() { format!("{:.*e}", digits - 1, number).parse().unwrap_or(0.0) } else { 0.0 })
        .collect();
    Ok(build_floats_value(rounded))
}
