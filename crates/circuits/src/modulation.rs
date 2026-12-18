//! The numbers of lib/modulation.lisp: random bits, carriers, noise, and nearest points.

use std::f64::consts::TAU;

use super::netlist::{evaluate_number, read_list};
use lunarsolve_kernels::random::RandomNumbers;
use lunarsolve_vm::rational::Rational;
use lunarsolve_kernels::signal::values::build_vector;
use lunarsolve_vm::value::Value;

/// Waves are rounded to a millionth, so lists print short.
const PRECISION: f64 = 1e6;

/// A number rounded to a millionth: exact when it is whole, approximate otherwise.
pub fn build_rounded_number(number: f64) -> Value {
    let scaled = (number * PRECISION).round();
    if !scaled.is_finite() || scaled.abs() > 9e15 {
        return Value::Number(Rational::ZERO);
    }
    let rounded = Rational::parse_literal(&format!("{}/{}", scaled as i64, PRECISION as i64)).unwrap_or(Rational::ZERO);
    if scaled % PRECISION == 0.0 {
        Value::Number(rounded)
    } else {
        Value::Number(rounded.mark_approximate(6))
    }
}

fn build_rounded_complex(real: f64, imaginary: f64) -> Value {
    let real = build_rounded_number(real);
    let imaginary = build_rounded_number(imaginary);
    let is_zero = |value: &Value| matches!(value, Value::Number(number) if *number == Rational::ZERO);
    if is_zero(&imaginary) {
        return real;
    }
    let unit = Value::Symbol("ⅈ".into());
    let imaginary_part = Value::List(vec![Value::Symbol("*".into()), imaginary, unit].into());
    if is_zero(&real) {
        return imaginary_part;
    }
    Value::List(vec![Value::Symbol("+".into()), real, imaginary_part].into())
}

fn read_count(value: &Value, what: &str) -> Result<usize, String> {
    match value {
        Value::Number(number) => number.to_index().ok_or_else(|| format!("{what} needs a whole number, got {value}")),
        _ => Err(format!("{what} needs a whole number, got {value}")),
    }
}

fn start_random_numbers(seed: &Value) -> RandomNumbers {
    match seed {
        Value::Number(number) if number.to_index().is_some() => {
            RandomNumbers::start_with_seed(number.to_index().unwrap_or(0) as u64 + 1)
        }
        _ => RandomNumbers::start_new(),
    }
}

pub fn build_random_bits(count: &Value, seed: &Value) -> Result<Value, String> {
    let count = read_count(count, "random_bits")?;
    let mut random = start_random_numbers(seed);
    let bits = (0..count)
        .map(|_| Value::Number(Rational::from_count(usize::from(random.next_unit() < 0.5))))
        .collect();
    Ok(build_vector(bits))
}

pub fn convert_text_to_bits(text: &Value) -> Result<Value, String> {
    let Value::Text(characters) = text else {
        return Err(format!("text_to_bits expects a text, got {text}"));
    };
    let text: String = characters.iter().collect();
    let bits = text
        .bytes()
        .flat_map(|byte| (0..8).rev().map(move |shift| (byte >> shift) & 1))
        .map(|bit| Value::Number(Rational::from_count(usize::from(bit))))
        .collect();
    Ok(build_vector(bits))
}

pub fn convert_bits_to_text(bits: &Value) -> Result<Value, String> {
    let bits = read_list(bits)?
        .iter()
        .skip(1)
        .map(|bit| read_count(bit, "bits_to_text"))
        .collect::<Result<Vec<_>, _>>()?;
    // The padding of the last symbol leaves a few bits over: they make no byte.
    let bytes: Vec<u8> = bits
        .chunks_exact(8)
        .map(|chunk| chunk.iter().fold(0u8, |byte, bit| (byte << 1) | (*bit as u8 & 1)))
        .collect();
    Ok(Value::build_text(&String::from_utf8_lossy(&bytes)))
}

/// ([] ([] re im) ...) -> [(re, im)]
fn read_complex_parts(value: &Value, what: &str) -> Result<Vec<(f64, f64)>, String> {
    read_list(value)?
        .iter()
        .skip(1)
        .map(|parts| {
            let parts = read_list(parts)?;
            match &parts[..] {
                [_, real, imaginary] => Ok((evaluate_number(real, what)?, evaluate_number(imaginary, what)?)),
                _ => Err(format!("{what} expects complex numbers")),
            }
        })
        .collect()
}

/// For each symbol, the label (position) of the nearest point.
pub fn find_nearest_points(symbols: &Value, points: &Value) -> Result<Value, String> {
    let symbols = read_complex_parts(symbols, "the symbols")?;
    let points = read_complex_parts(points, "the points")?;
    let labels = symbols
        .iter()
        .map(|(real, imaginary)| {
            let distance = |point: &(f64, f64)| (point.0 - real).powi(2) + (point.1 - imaginary).powi(2);
            let nearest = (0..points.len())
                .min_by(|a, b| distance(&points[*a]).total_cmp(&distance(&points[*b])))
                .unwrap_or(0);
            Value::Number(Rational::from_count(nearest))
        })
        .collect();
    Ok(build_vector(labels))
}

/// re(z)*cos(2*pi*c*n/N) - im(z)*sin(2*pi*c*n/N), N samples per symbol.
pub fn modulate_symbols(symbols: &Value, samples: &Value, cycles: &Value) -> Result<Value, String> {
    let symbols = read_complex_parts(symbols, "modulate")?;
    let samples = read_count(samples, "modulate")?;
    let cycles = read_count(cycles, "modulate")? as f64;
    let mut wave = Vec::with_capacity(symbols.len() * samples);
    for (real, imaginary) in symbols {
        for index in 0..samples {
            let angle = TAU * cycles * index as f64 / samples as f64;
            wave.push(build_rounded_number(real * angle.cos() - imaginary * angle.sin()));
        }
    }
    Ok(build_vector(wave))
}

/// Multiplies by the carrier and averages each symbol: the inverse of modulate_symbols.
pub fn demodulate_signal(signal: &Value, samples: &Value, cycles: &Value) -> Result<Value, String> {
    let signal: Vec<f64> = read_list(signal)?
        .iter()
        .skip(1)
        .map(|value| evaluate_number(value, "demodulate"))
        .collect::<Result<_, _>>()?;
    let samples = read_count(samples, "demodulate")?;
    let cycles = read_count(cycles, "demodulate")? as f64;
    if cycles == 0.0 {
        return Err("demodulate needs at least 1 carrier cycle per symbol".to_string());
    }
    let symbols = signal
        .chunks(samples)
        .filter(|chunk| chunk.len() == samples)
        .map(|chunk| {
            let (mut real, mut imaginary) = (0.0, 0.0);
            for (index, value) in chunk.iter().enumerate() {
                let angle = TAU * cycles * index as f64 / samples as f64;
                real += value * angle.cos();
                imaginary -= value * angle.sin();
            }
            let scale = 2.0 / samples as f64;
            build_rounded_complex(real * scale, imaginary * scale)
        })
        .collect();
    Ok(build_vector(symbols))
}

/// Gaussian noise on each real and imaginary part, by Box-Muller.
pub fn add_gaussian_noise(signal: &Value, sigma: &Value, seed: &Value) -> Result<Value, String> {
    let signal = read_complex_parts(signal, "add_noise")?;
    let sigma = evaluate_number(sigma, "add_noise")?;
    let mut random = start_random_numbers(seed);
    let mut draw_normal = || {
        let first = random.next_unit().max(f64::MIN_POSITIVE);
        let second = random.next_unit();
        (-2.0 * first.ln()).sqrt() * (TAU * second).cos()
    };
    let is_real = signal.iter().all(|(_, imaginary)| *imaginary == 0.0);
    let noisy = signal
        .iter()
        .map(|(real, imaginary)| {
            let real = real + sigma * draw_normal();
            if is_real {
                build_rounded_number(real)
            } else {
                build_rounded_complex(real, imaginary + sigma * draw_normal())
            }
        })
        .collect();
    Ok(build_vector(noisy))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rounds_numbers_to_a_millionth() {
        assert_eq!(build_rounded_number(2.0).to_string(), "2");
        assert_eq!(build_rounded_number(0.0).to_string(), "0");
    }
}
