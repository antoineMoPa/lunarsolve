//! Numeric roots of a polynomial, for `solve` when no exact root exists.
//!
//!   (polynomial-roots real-parts imaginary-parts)
//!       the coefficients from the highest power down, as floats or lists of numbers.
//!       Returns every complex root, each as (list real imaginary), rounded to 1e-9.

use crate::floats::read_floats;
use crate::signal::fft::Complex;
use crate::signal::values::round_to_rational;
use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

pub static NATIVES: [NativeFunction; 1] =
    [NativeFunction { name: "polynomial-roots", call: call_polynomial_roots }];

const MAXIMUM_ROUNDS: usize = 2000;
const MAXIMUM_DEGREE: usize = 200;

fn call_polynomial_roots(arguments: &[Value]) -> Result<Value, String> {
    let [real, imaginary] = arguments else {
        return Err("polynomial-roots: expects real parts and imaginary parts".to_string());
    };
    let real = read_floats(real).map_err(|e| format!("polynomial-roots: {e}"))?;
    let imaginary = read_floats(imaginary).map_err(|e| format!("polynomial-roots: {e}"))?;
    if real.len() != imaginary.len() {
        return Err("polynomial-roots: as many imaginary parts as real parts".to_string());
    }
    let coefficients: Vec<Complex> =
        real.iter().zip(imaginary.iter()).map(|(&re, &im)| Complex { re, im }).collect();
    let roots = find_polynomial_roots(&coefficients)?;
    let items = roots
        .into_iter()
        .map(|root| {
            Value::List(
                vec![Value::Number(round_to_rational(root.re)), Value::Number(round_to_rational(root.im))]
                    .into(),
            )
        })
        .collect::<Vec<_>>();
    Ok(Value::List(items.into()))
}

/// Every root, by the Aberth method: real roots first, each group sorted by real part. Imaginary parts
/// far smaller than the root become 0.
pub fn find_polynomial_roots(coefficients: &[Complex]) -> Result<Vec<Complex>, String> {
    let first_nonzero = coefficients.iter().position(|c| c.re != 0.0 || c.im != 0.0);
    let Some(first_nonzero) = first_nonzero else {
        return Err("polynomial-roots: every coefficient is 0".to_string());
    };
    let coefficients = &coefficients[first_nonzero..];
    let degree = coefficients.len() - 1;
    if degree > MAXIMUM_DEGREE {
        return Err(format!("polynomial-roots: the degree is at most {MAXIMUM_DEGREE}"));
    }
    if coefficients.iter().any(|c| !c.re.is_finite() || !c.im.is_finite()) {
        return Err("polynomial-roots: the coefficients must be finite".to_string());
    }
    let leading = coefficients[0];
    let monic: Vec<Complex> = coefficients.iter().map(|&c| divide(c, leading)).collect();
    let mut roots = place_starting_roots(&monic);
    for _ in 0..MAXIMUM_ROUNDS {
        let mut largest_step: f64 = 0.0;
        for index in 0..degree {
            let root = roots[index];
            let (value, slope) = evaluate_with_slope(&monic, root);
            if value.re == 0.0 && value.im == 0.0 {
                continue;
            }
            let ratio = divide(value, slope);
            let mut repulsion = Complex { re: 0.0, im: 0.0 };
            for (other_index, &other) in roots.iter().enumerate() {
                if other_index != index {
                    repulsion = add(repulsion, divide(Complex { re: 1.0, im: 0.0 }, subtract(root, other)));
                }
            }
            let denominator = subtract(Complex { re: 1.0, im: 0.0 }, multiply(ratio, repulsion));
            let step = divide(ratio, denominator);
            if step.re.is_finite() && step.im.is_finite() {
                roots[index] = subtract(root, step);
                largest_step = largest_step.max(size(step) / (1.0 + size(roots[index])));
            }
        }
        if largest_step < 1e-15 {
            break;
        }
    }
    for root in &mut roots {
        if root.im.abs() < 1e-10 * (1.0 + root.re.abs()) {
            root.im = 0.0;
        }
    }
    // Real roots first.
    roots.sort_by(|a, b| (a.im != 0.0).cmp(&(b.im != 0.0)).then(a.re.total_cmp(&b.re)).then(a.im.total_cmp(&b.im)));
    Ok(roots)
}

/// Points on a circle as large as the roots, turned a little so that none starts on a symmetry.
fn place_starting_roots(monic: &[Complex]) -> Vec<Complex> {
    let degree = monic.len() - 1;
    let radius = 1.0 + monic[1..].iter().map(|&c| size(c)).fold(0.0, f64::max);
    let radius = radius.min(1e6);
    (0..degree)
        .map(|k| {
            let angle = std::f64::consts::TAU * k as f64 / degree as f64 + 0.4;
            Complex { re: radius * angle.cos() / 2.0, im: radius * angle.sin() / 2.0 }
        })
        .collect()
}

/// p(x) and p'(x) by Horner's rule.
fn evaluate_with_slope(coefficients: &[Complex], x: Complex) -> (Complex, Complex) {
    let mut value = coefficients[0];
    let mut slope = Complex { re: 0.0, im: 0.0 };
    for &coefficient in &coefficients[1..] {
        slope = add(multiply(slope, x), value);
        value = add(multiply(value, x), coefficient);
    }
    (value, slope)
}

fn add(a: Complex, b: Complex) -> Complex {
    Complex { re: a.re + b.re, im: a.im + b.im }
}

fn subtract(a: Complex, b: Complex) -> Complex {
    Complex { re: a.re - b.re, im: a.im - b.im }
}

fn multiply(a: Complex, b: Complex) -> Complex {
    Complex { re: a.re * b.re - a.im * b.im, im: a.re * b.im + a.im * b.re }
}

fn divide(a: Complex, b: Complex) -> Complex {
    let scale = b.re * b.re + b.im * b.im;
    Complex { re: (a.re * b.re + a.im * b.im) / scale, im: (a.im * b.re - a.re * b.im) / scale }
}

fn size(a: Complex) -> f64 {
    a.re.hypot(a.im)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn real(numbers: &[f64]) -> Vec<Complex> {
        numbers.iter().map(|&re| Complex { re, im: 0.0 }).collect()
    }

    #[test]
    fn finds_the_real_roots_of_a_cubic() {
        // x^3 - 2x - 5: one real root near 2.0946, two complex ones.
        let roots = find_polynomial_roots(&real(&[1.0, 0.0, -2.0, -5.0])).unwrap();
        assert_eq!(roots.len(), 3);
        let real_roots: Vec<_> = roots.iter().filter(|r| r.im == 0.0).collect();
        assert_eq!(real_roots.len(), 1);
        assert!((real_roots[0].re - 2.0945514815).abs() < 1e-9);
    }

    #[test]
    fn finds_repeated_and_spread_roots() {
        // (x - 1)(x - 2)(x - 3)(x - 4)(x - 5)
        let roots = find_polynomial_roots(&real(&[1.0, -15.0, 85.0, -225.0, 274.0, -120.0])).unwrap();
        for (root, expected) in roots.iter().zip([1.0, 2.0, 3.0, 4.0, 5.0]) {
            assert!((root.re - expected).abs() < 1e-9 && root.im == 0.0, "{} {}", root.re, root.im);
        }
    }

    #[test]
    fn refuses_a_zero_polynomial() {
        assert!(find_polynomial_roots(&real(&[0.0, 0.0])).is_err());
    }
}
