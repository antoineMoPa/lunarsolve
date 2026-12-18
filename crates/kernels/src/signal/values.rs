//! Converts between math lists of numbers and Rust vectors.

use super::fft::Complex;
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

/// FFT results are rounded to this precision, so tiny rounding errors become exact numbers.
const PRECISION: f64 = 1e9;

pub fn read_items(value: &Value, what: &str) -> Result<Vec<Value>, String> {
    match value {
        Value::List(items) => match &items.copy_to_vec()[..] {
            [Value::Symbol(head), rest @ ..] if &**head == "[]" => Ok(rest.to_vec()),
            _ => Err(format!("expected {what}, got {value}")),
        },
        _ => Err(format!("expected {what}, got {value}")),
    }
}

pub fn read_number_vector(value: &Value) -> Result<Vec<Rational>, String> {
    read_items(value, "a list of numbers")?
        .iter()
        .map(|item| match item {
            Value::Number(number) => Ok(number.clone()),
            other => Err(format!("expected a list of numbers, got {other} in it")),
        })
        .collect()
}

/// Rows of equal length, at least one.
pub fn read_number_matrix(value: &Value) -> Result<Vec<Vec<Rational>>, String> {
    let rows: Vec<Vec<Rational>> = read_items(value, "a matrix like [[1, 2], [3, 4]]")?
        .iter()
        .map(read_number_vector)
        .collect::<Result<_, _>>()?;
    let width = rows.first().map_or(0, Vec::len);
    if rows.is_empty() || width == 0 || rows.iter().any(|row| row.len() != width) {
        return Err("expected a matrix with rows of the same length".to_string());
    }
    Ok(rows)
}

pub fn build_vector(items: Vec<Value>) -> Value {
    let mut all = vec![Value::Symbol("[]".into())];
    all.extend(items);
    Value::List(all.into())
}

pub fn build_number_vector(numbers: Vec<Rational>) -> Value {
    build_vector(numbers.into_iter().map(Value::Number).collect())
}

pub fn build_number_matrix(rows: Vec<Vec<Rational>>) -> Value {
    build_vector(rows.into_iter().map(build_number_vector).collect())
}

/// Rounds to 1e-9. Returns exactly 0 for tiny numbers.
pub fn round_to_rational(number: f64) -> Rational {
    let scaled = (number * PRECISION).round();
    if !scaled.is_finite() || scaled.abs() > 9e18 {
        return Rational::ZERO;
    }
    let text = format!("{}/{}", scaled as i64, PRECISION as i64);
    let rounded = Rational::parse_literal(&text).unwrap_or(Rational::ZERO);
    // Whole numbers and simple fractions stay exact. The rest prints as a decimal.
    if rounded.get_denominator().compare_number(&Rational::parse_literal("100").unwrap_or(Rational::ONE)).is_gt() {
        rounded.mark_approximate(10)
    } else {
        rounded
    }
}

pub fn expect_text(value: &Value) -> Result<String, String> {
    match value {
        Value::Text(characters) => Ok(characters.iter().collect()),
        other => Err(format!("expected a text like \"image.png\", got {other}")),
    }
}

/// Reads a number or a formula like `3 + 4*ⅈ` as a complex number.
pub fn read_complex(value: &Value) -> Result<Complex, String> {
    let fail = || format!("expected numbers or complex numbers, got {value}");
    match value {
        Value::Number(number) => Ok(Complex::new(number.to_float(), 0.0)),
        Value::Symbol(name) if &**name == "ⅈ" => Ok(Complex::new(0.0, 1.0)),
        Value::Symbol(name) if &**name == "π" => Ok(Complex::new(std::f64::consts::PI, 0.0)),
        Value::List(items) => {
            let parts = items.copy_to_vec();
            let [Value::Symbol(operation), operands @ ..] = &parts[..] else {
                return Err(fail());
            };
            let operands: Vec<Complex> = operands
                .iter()
                .map(read_complex)
                .collect::<Result<_, _>>()?;
            match (&**operation, &operands[..]) {
                ("+", _) => Ok(operands.iter().fold(Complex::ZERO, |a, b| a.add(*b))),
                ("*", _) => Ok(operands.iter().fold(Complex::ONE, |a, b| a.multiply(*b))),
                ("-", [only]) => Ok(only.negate()),
                ("-", [first, others @ ..]) => {
                    Ok(others.iter().fold(*first, |a, b| a.add(b.negate())))
                }
                ("/", [first, others @ ..]) => others
                    .iter()
                    .try_fold(*first, |a, b| a.divide(*b).ok_or_else(fail)),
                ("^", [base, exponent]) if exponent.im == 0.0 && exponent.re.fract() == 0.0 => {
                    base.raise_to_integer(exponent.re as i32).ok_or_else(fail)
                }
                _ => Err(fail()),
            }
        }
        _ => Err(fail()),
    }
}

/// Builds `re + im*ⅈ` in the standard form: a plain number when im is 0.
pub fn build_complex_value(number: Complex) -> Value {
    let re = round_to_rational(number.re);
    let im = round_to_rational(number.im);
    if im == Rational::ZERO {
        return Value::Number(re);
    }
    let unit = Value::Symbol("ⅈ".into());
    let imaginary = if im == Rational::ONE {
        unit
    } else {
        Value::List(vec![Value::Symbol("*".into()), Value::Number(im), unit].into())
    };
    if re == Rational::ZERO {
        return imaginary;
    }
    Value::List(vec![Value::Symbol("+".into()), Value::Number(re), imaginary].into())
}
