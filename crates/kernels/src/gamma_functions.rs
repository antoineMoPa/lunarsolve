//! The family of the gamma function on floating point numbers: its logarithm, the derivative of
//! that logarithm, and its share up to a point. Formulas call them by name (numeric.rs).

use crate::numeric::FloatFunction;

pub static FLOAT_FUNCTIONS: [FloatFunction; 3] = [
    FloatFunction::One("ln_gamma", ln_gamma),
    FloatFunction::One("digamma", digamma),
    FloatFunction::Two("gamma_share", gamma_share),
];

/// From here up, the asymptotic series are accurate to about 1e-16.
const SERIES_START: f64 = 12.0;

/// ln(gamma(x)) for x above 0, without the overflow of gamma. NaN elsewhere.
pub fn ln_gamma(x: f64) -> f64 {
    if x.is_nan() || x <= 0.0 {
        return f64::NAN;
    }
    // gamma(x) = gamma(x + n)/(x*(x + 1)*...), then Stirling's series.
    let (mut shifted, mut product) = (x, 1.0);
    while shifted < SERIES_START {
        product *= shifted;
        shifted += 1.0;
    }
    let inverse = 1.0 / shifted;
    let square = inverse * inverse;
    let series = inverse
        * (1.0 / 12.0
            - square * (1.0 / 360.0 - square * (1.0 / 1260.0 - square * (1.0 / 1680.0 - square / 1188.0))));
    (shifted - 0.5) * shifted.ln() - shifted + 0.5 * std::f64::consts::TAU.ln() + series - product.ln()
}

/// The derivative of ln(gamma(x)), for x above 0. NaN elsewhere.
pub fn digamma(x: f64) -> f64 {
    if x.is_nan() || x <= 0.0 {
        return f64::NAN;
    }
    let (mut shifted, mut sum) = (x, 0.0);
    while shifted < SERIES_START {
        sum += 1.0 / shifted;
        shifted += 1.0;
    }
    let square = 1.0 / (shifted * shifted);
    let series = square
        * (1.0 / 12.0
            - square * (1.0 / 120.0 - square * (1.0 / 252.0 - square * (1.0 / 240.0 - square / 132.0))));
    shifted.ln() - 0.5 / shifted - series - sum
}

/// The integral of t^(shape - 1)*e^-t from 0 to x, divided by gamma(shape): from 0 to 1.
pub fn gamma_share(shape: f64, x: f64) -> f64 {
    if shape.is_nan() || x.is_nan() || shape <= 0.0 {
        return f64::NAN;
    }
    if x <= 0.0 {
        return 0.0;
    }
    if x.is_infinite() {
        return 1.0;
    }
    let scale = (shape * x.ln() - x - ln_gamma(shape)).exp();
    // Both sums need about sqrt(shape) terms around x = shape.
    let most_terms = 500 + (20.0 * shape.sqrt()) as usize;
    if x < shape + 1.0 {
        let mut term = 1.0 / shape;
        let mut sum = term;
        for n in 1..most_terms {
            term *= x / (shape + n as f64);
            sum += term;
            if term < sum * 1e-17 {
                break;
            }
        }
        (sum * scale).min(1.0)
    } else {
        // The rest above x, as a continued fraction (Lentz).
        const TINY: f64 = 1e-300;
        let mut b = x + 1.0 - shape;
        let mut c = 1.0 / TINY;
        let mut d = 1.0 / b;
        let mut fraction = d;
        for n in 1..most_terms {
            let a = -(n as f64) * (n as f64 - shape);
            b += 2.0;
            d = a * d + b;
            d = 1.0 / if d.abs() < TINY { TINY } else { d };
            c = b + a / c;
            c = if c.abs() < TINY { TINY } else { c };
            fraction *= d * c;
            if (d * c - 1.0).abs() < 1e-16 {
                break;
            }
        }
        (1.0 - scale * fraction).clamp(0.0, 1.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn assert_close(actual: f64, expected: f64) {
        assert!((actual - expected).abs() < 1e-13 * expected.abs().max(1.0), "{actual} is not {expected}");
    }

    #[test]
    fn computes_the_logarithm_and_its_derivative() {
        assert_close(ln_gamma(5.0), 24f64.ln());
        assert_close(ln_gamma(0.5), std::f64::consts::PI.sqrt().ln());
        assert_close(ln_gamma(1.0), 0.0);
        // The sum of ln(k) up to 299.
        assert_close(ln_gamma(300.0), (1..300).map(|k| f64::from(k).ln()).sum());
        assert_close(digamma(1.0), -0.577_215_664_901_532_9);
        assert_close(digamma(0.5), -0.577_215_664_901_532_9 - 2.0 * 2f64.ln());
        assert!(ln_gamma(-0.5).is_nan() && digamma(0.0).is_nan());
    }

    #[test]
    fn computes_the_share_on_both_sides_of_the_shape() {
        for x in [0.1, 1.0, 2.9, 3.0, 4.0, 4.1, 12.0, 40.0] {
            // Whole shapes have a closed form: 1 - e^-x*(1 + x + x^2/2) for 3.
            assert_close(gamma_share(3.0, x), 1.0 - (-x).exp() * (1.0 + x + x * x / 2.0));
            assert!((gamma_share(0.5, x) - crate::activations::erf(x.sqrt())).abs() < 1e-11, "{x}");
        }
        assert_close(gamma_share(2.5, 0.0), 0.0);
        // Large shapes: half of the values are below about shape - 1/3.
        assert!((gamma_share(1e4, 1e4 - 1.0 / 3.0) - 0.5).abs() < 1e-5);
    }
}
