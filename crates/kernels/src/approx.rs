//! approx(formula, digits): replaces the numeric parts of a formula by decimal numbers.
//! The results are exact rationals marked as approximate, so they print as decimals.
//! Up to 15 digits the numbers go through f64. Beyond that, sums, products, integer powers,
//! square roots and π are computed on rationals (π is known to 45 digits); the rest uses f64.

use num_bigint::BigInt;

use crate::activations;
use lunarsolve_vm::rational::Rational;
use crate::signal::fft::Complex;
use lunarsolve_vm::value::Value;

const FLOAT_DIGITS: u32 = 15;
const MAX_PRECISE_DIGITS: u32 = 45;
const PI_TEXT: &str = "3.14159265358979323846264338327950288419716939937510";

pub fn approximate_formula(value: &Value, digits: u32) -> Result<Value, String> {
    match value {
        Value::Number(number) => Ok(Value::Number(approximate_number(number, digits))),
        Value::Symbol(_) => match evaluate_numerically(value, digits) {
            Some(number) => Ok(build_number_value(number, digits)),
            None => Ok(value.clone()),
        },
        Value::List(items) => {
            if let Some(number) = evaluate_numerically(value, digits) {
                return Ok(build_number_value(number, digits));
            }
            let parts = items.copy_to_vec();
            if matches!(&parts[..], [Value::Symbol(head), ..] if &**head == "plot") {
                return Ok(value.clone());
            }
            let approximated: Result<Vec<Value>, String> = parts
                .iter()
                .map(|part| approximate_formula(part, digits))
                .collect();
            Ok(Value::List(approximated?.into()))
        }
        _ => Ok(value.clone()),
    }
}

/// A number the formula evaluates to: exact up to its digits, or from f64.
enum NumericValue {
    Precise(Rational),
    Complex(Complex),
}

fn evaluate_numerically(formula: &Value, digits: u32) -> Option<NumericValue> {
    if digits > FLOAT_DIGITS && digits <= MAX_PRECISE_DIGITS {
        if let Some(number) = evaluate_precisely(formula, digits) {
            return Some(NumericValue::Precise(number));
        }
    }
    evaluate_complex(formula).map(NumericValue::Complex)
}

/// An integer stays exact. Anything else gets the mark.
fn approximate_number(number: &Rational, digits: u32) -> Rational {
    mark_rounded(number.round_to_digits(digits), digits)
}

fn mark_rounded(rounded: Rational, digits: u32) -> Rational {
    if rounded.get_denominator() == Rational::ONE {
        rounded
    } else {
        rounded.mark_approximate(digits.min(255) as u8)
    }
}

/// The rational closest to a float, with that many significant digits.
fn convert_float_to_rational(number: f64, digits: u32) -> Rational {
    let float_digits = digits.min(FLOAT_DIGITS).max(1);
    let text = format!("{:.*e}", (float_digits - 1) as usize, number);
    let Some((mantissa, exponent)) = text.split_once('e') else {
        return Rational::ZERO;
    };
    let Ok(exponent) = exponent.parse::<i32>() else {
        return Rational::ZERO;
    };
    let Ok(mantissa) = mantissa.replace('.', "").parse::<BigInt>() else {
        return Rational::ZERO;
    };
    let shift = exponent - (float_digits as i32 - 1);
    let power = Rational::from_big_integer(BigInt::from(10).pow(shift.unsigned_abs()));
    let integer = Rational::from_big_integer(mantissa);
    if shift >= 0 {
        integer.multiply_number(&power)
    } else {
        integer.divide_number(&power).unwrap_or(Rational::ZERO)
    }
}

fn build_number_value(number: NumericValue, digits: u32) -> Value {
    match number {
        NumericValue::Precise(number) => Value::Number(approximate_number(&number, digits)),
        NumericValue::Complex(number) => build_complex_value(number, digits),
    }
}

fn build_complex_value(number: Complex, digits: u32) -> Value {
    let size = number.re.hypot(number.im);
    let clean = |part: f64| if part.abs() <= size * 1e-14 { 0.0 } else { part };
    let convert = |part: f64| mark_rounded(convert_float_to_rational(clean(part), digits), digits);
    let (re, im) = (convert(number.re), convert(number.im));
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

fn split_call(formula: &Value) -> Option<(String, Vec<Value>)> {
    let Value::List(items) = formula else {
        return None;
    };
    match &items.copy_to_vec()[..] {
        [Value::Symbol(name), operands @ ..] => Some((name.to_string(), operands.to_vec())),
        _ => None,
    }
}

// ---- digits beyond f64 ----

fn evaluate_precisely(formula: &Value, digits: u32) -> Option<Rational> {
    let working = digits + 10;
    let keep = |number: Rational| number.round_to_digits(working);
    match formula {
        Value::Number(number) => Some(number.clone()),
        Value::Symbol(name) if &**name == "π" => {
            Some(Rational::parse_literal(PI_TEXT).ok()?.round_to_digits(working))
        }
        Value::List(_) => {
            let (name, operands) = split_call(formula)?;
            let numbers: Option<Vec<Rational>> = operands
                .iter()
                .map(|operand| evaluate_precisely(operand, digits))
                .collect();
            let numbers = numbers?;
            match (name.as_str(), &numbers[..]) {
                ("+", _) => Some(keep(
                    numbers.iter().fold(Rational::ZERO, |a, b| a.add_number(b)),
                )),
                ("*", _) => Some(keep(
                    numbers.iter().fold(Rational::ONE, |a, b| a.multiply_number(b)),
                )),
                ("^", [base, exponent]) => {
                    if let Some(power) = exponent.to_small_integer() {
                        raise_to_integer(base, power).map(keep)
                    } else if *exponent == Rational::parse_literal("1/2").ok()? {
                        calculate_square_root(base, working)
                    } else {
                        None
                    }
                }
                _ => None,
            }
        }
        _ => None,
    }
}

fn raise_to_integer(base: &Rational, power: i32) -> Option<Rational> {
    if power.unsigned_abs() > 1000 {
        return None;
    }
    let mut result = Rational::ONE;
    for _ in 0..power.unsigned_abs() {
        result = result.multiply_number(base).round_to_digits(80);
    }
    if power < 0 {
        Rational::ONE.divide_number(&result).ok()
    } else {
        Some(result)
    }
}

/// The square root of a non-negative rational, with `digits` correct digits.
fn calculate_square_root(number: &Rational, digits: u32) -> Option<Rational> {
    if number.compare_number(&Rational::ZERO).is_lt() {
        return None;
    }
    let scale = BigInt::from(10).pow(2 * digits + 4);
    let scaled = number
        .multiply_number(&Rational::from_big_integer(scale))
        .round_down()
        .to_big_integer()?;
    let root = Rational::from_big_integer(scaled.sqrt());
    let divisor = Rational::from_big_integer(BigInt::from(10).pow(digits + 2));
    root.divide_number(&divisor).ok()
}

// ---- f64 ----

fn evaluate_complex(formula: &Value) -> Option<Complex> {
    match formula {
        Value::Number(number) => Some(Complex::new(number.to_float(), 0.0)),
        Value::Symbol(name) if &**name == "π" => Some(Complex::new(std::f64::consts::PI, 0.0)),
        Value::Symbol(name) if &**name == "ⅈ" => Some(Complex::new(0.0, 1.0)),
        Value::List(_) => {
            let (name, operands) = split_call(formula)?;
            let numbers: Option<Vec<Complex>> = operands.iter().map(evaluate_complex).collect();
            let numbers = numbers?;
            let result = apply_function(&name, &numbers)?;
            (result.re.is_finite() && result.im.is_finite()).then_some(result)
        }
        _ => None,
    }
}

fn apply_function(name: &str, numbers: &[Complex]) -> Option<Complex> {
    let real = |function: fn(f64) -> f64| match numbers {
        [x] if x.im == 0.0 => Some(Complex::new(function(x.re), 0.0)),
        _ => None,
    };
    match (name, numbers) {
        ("+", _) => Some(numbers.iter().fold(Complex::ZERO, |a, b| a.add(*b))),
        ("*", _) => Some(numbers.iter().fold(Complex::ONE, |a, b| a.multiply(*b))),
        ("^", [base, exponent]) => raise_to_power(*base, *exponent),
        ("exp", [x]) => Some(exponentiate(*x)),
        ("ln", [x]) => take_logarithm(*x),
        ("sin", [x]) => Some(Complex::new(
            x.re.sin() * x.im.cosh(),
            x.re.cos() * x.im.sinh(),
        )),
        ("cos", [x]) => Some(Complex::new(
            x.re.cos() * x.im.cosh(),
            -x.re.sin() * x.im.sinh(),
        )),
        ("abs", [x]) => Some(Complex::new(x.re.hypot(x.im), 0.0)),
        ("atan", _) => real(f64::atan),
        ("tanh", _) => real(f64::tanh),
        ("relu", _) => real(activations::relu),
        ("step", _) => real(activations::step),
        ("sigmoid", _) => real(activations::sigmoid),
        ("softplus", _) => real(activations::softplus),
        ("gelu", _) => real(activations::gelu),
        ("silu", _) => real(activations::silu),
        ("erf", _) => real(activations::erf),
        ("leaky_relu", [x, slope]) if x.im == 0.0 && slope.im == 0.0 => {
            Some(Complex::new(activations::leaky_relu(x.re, slope.re), 0.0))
        }
        ("elu", [x, scale]) if x.im == 0.0 && scale.im == 0.0 => {
            Some(Complex::new(activations::elu(x.re, scale.re), 0.0))
        }
        _ => None,
    }
}

fn exponentiate(x: Complex) -> Complex {
    let size = x.re.exp();
    Complex::new(size * x.im.cos(), size * x.im.sin())
}

fn take_logarithm(x: Complex) -> Option<Complex> {
    (x.re != 0.0 || x.im != 0.0).then(|| Complex::new(x.re.hypot(x.im).ln(), x.im.atan2(x.re)))
}

fn raise_to_power(base: Complex, exponent: Complex) -> Option<Complex> {
    if exponent.im == 0.0 {
        if exponent.re.fract() == 0.0 && exponent.re.abs() <= 1000.0 {
            return base.raise_to_integer(exponent.re as i32);
        }
        if base.im == 0.0 && base.re > 0.0 {
            return Some(Complex::new(base.re.powf(exponent.re), 0.0));
        }
    }
    if base.re == 0.0 && base.im == 0.0 {
        return None;
    }
    Some(exponentiate(exponent.multiply(take_logarithm(base)?)))
}
