//! The discrete Fourier transform of any length: radix-2, with Bluestein for long odd sizes.

use std::f64::consts::PI;

use super::values::{build_complex_value, build_vector, read_complex, read_items};
use lunarsolve_vm::value::Value;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Complex {
    pub re: f64,
    pub im: f64,
}

impl Complex {
    pub const ZERO: Complex = Complex { re: 0.0, im: 0.0 };
    pub const ONE: Complex = Complex { re: 1.0, im: 0.0 };

    pub fn new(re: f64, im: f64) -> Self {
        Complex { re, im }
    }

    pub fn add(self, other: Self) -> Self {
        Complex::new(self.re + other.re, self.im + other.im)
    }

    pub fn negate(self) -> Self {
        Complex::new(-self.re, -self.im)
    }

    pub fn conjugate(self) -> Self {
        Complex::new(self.re, -self.im)
    }

    pub fn multiply(self, other: Self) -> Self {
        Complex::new(
            self.re * other.re - self.im * other.im,
            self.re * other.im + self.im * other.re,
        )
    }

    pub fn scale(self, factor: f64) -> Self {
        Complex::new(self.re * factor, self.im * factor)
    }

    pub fn divide(self, other: Self) -> Option<Self> {
        let size = other.re * other.re + other.im * other.im;
        (size != 0.0).then(|| self.multiply(other.conjugate()).scale(1.0 / size))
    }

    pub fn raise_to_integer(self, exponent: i32) -> Option<Self> {
        let mut result = Complex::ONE;
        for _ in 0..exponent.unsigned_abs().min(1000) {
            result = result.multiply(self);
        }
        if exponent < 0 {
            Complex::ONE.divide(result)
        } else {
            Some(result)
        }
    }

    /// exp(i * angle)
    fn from_angle(angle: f64) -> Self {
        Complex::new(angle.cos(), angle.sin())
    }
}

/// The transform of the numbers or complex numbers of a list. The inverse divides by the length.
pub fn transform_vector(vector: &Value, is_inverse: bool) -> Result<Value, String> {
    let input = read_complex_list(vector)?;
    let output = transform(&input, is_inverse);
    Ok(build_vector(
        output.into_iter().map(build_complex_value).collect(),
    ))
}

/// Transforms the rows, then the columns of a matrix.
pub fn transform_matrix(matrix: &Value, is_inverse: bool) -> Result<Value, String> {
    let rows: Vec<Vec<Complex>> = read_items(matrix, "a matrix like [[1, 2], [3, 4]]")?
        .iter()
        .map(read_complex_list)
        .collect::<Result<_, _>>()?;
    let width = rows.first().map_or(0, Vec::len);
    if rows.is_empty() || width == 0 || rows.iter().any(|row| row.len() != width) {
        return Err("expected a matrix with rows of the same length".to_string());
    }
    let rows: Vec<Vec<Complex>> = rows.iter().map(|row| transform(row, is_inverse)).collect();
    let mut columns: Vec<Vec<Complex>> = (0..width)
        .map(|column| rows.iter().map(|row| row[column]).collect())
        .collect();
    columns = columns
        .iter()
        .map(|column| transform(column, is_inverse))
        .collect();
    let items = (0..rows.len())
        .map(|row| {
            build_vector(
                columns
                    .iter()
                    .map(|column| build_complex_value(column[row]))
                    .collect(),
            )
        })
        .collect();
    Ok(build_vector(items))
}

fn read_complex_list(value: &Value) -> Result<Vec<Complex>, String> {
    let items = read_items(value, "a list of numbers")?;
    if items.is_empty() {
        return Err("the list is empty".to_string());
    }
    items.iter().map(read_complex).collect()
}

const DIRECT_SIZE_LIMIT: usize = 32;

pub fn transform(input: &[Complex], is_inverse: bool) -> Vec<Complex> {
    if is_inverse {
        // ifft(x) = conj(fft(conj(x))) / n
        let conjugated: Vec<Complex> = input.iter().map(|number| number.conjugate()).collect();
        let scale = 1.0 / input.len() as f64;
        return transform_forward(&conjugated)
            .into_iter()
            .map(|number| number.conjugate().scale(scale))
            .collect();
    }
    transform_forward(input)
}

fn transform_forward(input: &[Complex]) -> Vec<Complex> {
    let size = input.len();
    if size.is_power_of_two() {
        transform_with_radix_2(input)
    } else if size <= DIRECT_SIZE_LIMIT {
        transform_directly(input)
    } else {
        transform_with_bluestein(input)
    }
}

/// O(n^2), and the most accurate for short lists.
fn transform_directly(input: &[Complex]) -> Vec<Complex> {
    let size = input.len();
    (0..size)
        .map(|frequency| {
            input
                .iter()
                .enumerate()
                .fold(Complex::ZERO, |total, (position, number)| {
                    let turns = (frequency * position) % size;
                    let angle = -2.0 * PI * turns as f64 / size as f64;
                    total.add(number.multiply(Complex::from_angle(angle)))
                })
        })
        .collect()
}

/// The length must be a power of two.
fn transform_with_radix_2(input: &[Complex]) -> Vec<Complex> {
    let size = input.len();
    if size == 1 {
        return input.to_vec();
    }
    let mut data = input.to_vec();
    let bits = size.trailing_zeros();
    for index in 0..size {
        let swapped = index.reverse_bits() >> (usize::BITS - bits);
        if swapped > index {
            data.swap(index, swapped);
        }
    }
    let mut half = 1;
    while half < size {
        for start in (0..size).step_by(half * 2) {
            for offset in 0..half {
                let angle = -PI * offset as f64 / half as f64;
                let twiddle = Complex::from_angle(angle);
                let (even, odd) = (data[start + offset], data[start + offset + half]);
                let odd = odd.multiply(twiddle);
                data[start + offset] = even.add(odd);
                data[start + offset + half] = even.add(odd.negate());
            }
        }
        half *= 2;
    }
    data
}

/// Turns any length into a convolution of power of two size.
fn transform_with_bluestein(input: &[Complex]) -> Vec<Complex> {
    let size = input.len();
    let chirp: Vec<Complex> = (0..size)
        .map(|index| {
            // index^2 mod 2n keeps the angle small and accurate.
            let turns = (index * index) % (2 * size);
            Complex::from_angle(-PI * turns as f64 / size as f64)
        })
        .collect();
    let padded = (2 * size - 1).next_power_of_two();
    let mut left = vec![Complex::ZERO; padded];
    let mut right = vec![Complex::ZERO; padded];
    for index in 0..size {
        left[index] = input[index].multiply(chirp[index]);
        right[index] = chirp[index].conjugate();
        if index > 0 {
            right[padded - index] = chirp[index].conjugate();
        }
    }
    let (left, right) = (
        transform_with_radix_2(&left),
        transform_with_radix_2(&right),
    );
    let product: Vec<Complex> = left
        .iter()
        .zip(&right)
        .map(|(a, b)| a.multiply(*b))
        .collect();
    transform(&product, true)
        .into_iter()
        .take(size)
        .zip(&chirp)
        .map(|(number, factor)| number.multiply(*factor))
        .collect()
}
