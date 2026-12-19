//! Activation functions on floating point numbers, for plots. Mirrors lib/activations.lisp.
//! They reach formulas through the float function registry of numeric.rs.

use crate::numeric::FloatFunction;

/// What `register_float_functions` takes, so plots and approx know these names.
pub static FLOAT_FUNCTIONS: [FloatFunction; 11] = [
    FloatFunction::One("relu", relu),
    FloatFunction::One("step", step),
    FloatFunction::One("sigmoid", sigmoid),
    FloatFunction::One("softplus", softplus),
    FloatFunction::One("gelu", gelu),
    FloatFunction::One("silu", silu),
    FloatFunction::One("erf", erf),
    FloatFunction::One("asin", f64::asin),
    FloatFunction::One("gamma", gamma),
    FloatFunction::Two("leaky_relu", leaky_relu),
    FloatFunction::Two("elu", elu),
];

pub fn relu(x: f64) -> f64 {
    x.max(0.0)
}

/// 0 below zero, 1 from zero up.
pub fn step(x: f64) -> f64 {
    if x < 0.0 {
        0.0
    } else {
        1.0
    }
}

pub fn leaky_relu(x: f64, slope: f64) -> f64 {
    if x >= 0.0 {
        x
    } else {
        slope * x
    }
}

pub fn elu(x: f64, scale: f64) -> f64 {
    if x >= 0.0 {
        x
    } else {
        scale * x.exp_m1()
    }
}

pub fn sigmoid(x: f64) -> f64 {
    1.0 / (1.0 + (-x).exp())
}

/// ln(1 + e^x) without overflow.
pub fn softplus(x: f64) -> f64 {
    x.max(0.0) + (-x.abs()).exp().ln_1p()
}

pub fn silu(x: f64) -> f64 {
    x * sigmoid(x)
}

pub fn gelu(x: f64) -> f64 {
    0.5 * x * (1.0 + erf(x / std::f64::consts::SQRT_2))
}

/// The error function, accurate to about 1e-12.
pub fn erf(x: f64) -> f64 {
    if x.is_nan() {
        return x;
    }
    let size = x.abs();
    let value = if size < 2.5 {
        // Taylor series: 2/sqrt(pi) * sum (-1)^n x^(2n+1) / (n! (2n+1))
        let square = size * size;
        let mut term = size;
        let mut sum = size;
        for n in 1..80 {
            term *= -square / n as f64;
            let addition = term / (2 * n + 1) as f64;
            sum += addition;
            if addition.abs() < 1e-17 {
                break;
            }
        }
        2.0 / std::f64::consts::PI.sqrt() * sum
    } else if size > 6.0 {
        1.0
    } else {
        // Continued fraction of erfc: e^-x² / (sqrt(pi) (x + (1/2)/(x + 1/(x + (3/2)/(x + ...)))))
        let mut fraction = size;
        for k in (1..=60).rev() {
            fraction = size + (k as f64 / 2.0) / fraction;
        }
        1.0 - (-size * size).exp() / (std::f64::consts::PI.sqrt() * fraction)
    };
    value.copysign(x)
}

/// The gamma function, by Lanczos' formula: about 14 digits. NaN at 0, -1, -2...
pub fn gamma(x: f64) -> f64 {
    const COEFFICIENTS: [f64; 9] = [
        0.999_999_999_999_809_9,
        676.5203681218851,
        -1259.1392167224028,
        771.323_428_777_653_1,
        -176.615_029_162_140_6,
        12.507343278686905,
        -0.13857109526572012,
        9.984_369_578_019_572e-6,
        1.5056327351493116e-7,
    ];
    if x <= 0.0 && x.fract() == 0.0 {
        return f64::NAN;
    }
    if x < 0.5 {
        let pi = std::f64::consts::PI;
        return pi / ((pi * x).sin() * gamma(1.0 - x));
    }
    let shifted = x - 1.0;
    let sum: f64 = COEFFICIENTS[1..]
        .iter()
        .enumerate()
        .fold(COEFFICIENTS[0], |sum, (index, c)| sum + c / (shifted + index as f64 + 1.0));
    let t = shifted + 7.5;
    (2.0 * std::f64::consts::PI).sqrt() * t.powf(shifted + 0.5) * (-t).exp() * sum
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn computes_the_gamma_function() {
        for (x, expected) in [(5.0, 24.0), (0.5, 1.772453850905516), (-0.5, -3.544907701811032)] {
            assert!((gamma(x) - expected).abs() < 1e-12 * expected.abs() * 10.0, "{x}");
        }
    }

    #[test]
    fn computes_the_error_function() {
        for (x, expected) in [
            (0.0, 0.0),
            (0.5, 0.5204998778130465),
            (1.0, 0.8427007929497149),
            (2.0, 0.9953222650189527),
            (2.5, 0.9995930479825550),
            (3.0, 0.9999779095030014),
            (-1.0, -0.8427007929497149),
        ] {
            assert!((erf(x) - expected).abs() < 1e-9, "erf({x}) = {}", erf(x));
        }
    }
}
