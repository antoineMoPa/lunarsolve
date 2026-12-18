//! Exact filters: convolutions and the difference equation of an IIR filter.

use super::values::{
    build_number_matrix, build_number_vector, read_number_matrix, read_number_vector,
};
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

/// The full convolution, n + k - 1 numbers long.
pub fn convolve_vectors(vector: &Value, kernel: &Value) -> Result<Value, String> {
    let (vector, kernel) = (read_number_vector(vector)?, read_number_vector(kernel)?);
    if vector.is_empty() || kernel.is_empty() {
        return Err("expected lists with at least one number".to_string());
    }
    let mut output = vec![Rational::ZERO; vector.len() + kernel.len() - 1];
    for (position, number) in vector.iter().enumerate() {
        for (shift, weight) in kernel.iter().enumerate() {
            let slot = &mut output[position + shift];
            *slot = slot.add_number(&number.multiply_number(weight));
        }
    }
    Ok(build_number_vector(output))
}

/// A convolution as large as the matrix. The kernel is centered, and outside is zero.
pub fn convolve_matrices(matrix: &Value, kernel: &Value) -> Result<Value, String> {
    let (matrix, kernel) = (read_number_matrix(matrix)?, read_number_matrix(kernel)?);
    let (height, width) = (matrix.len(), matrix[0].len());
    let (kernel_height, kernel_width) = (kernel.len(), kernel[0].len());
    let (center_row, center_column) = ((kernel_height - 1) / 2, (kernel_width - 1) / 2);
    let mut output = vec![vec![Rational::ZERO; width]; height];
    for (row, output_row) in output.iter_mut().enumerate() {
        for (column, slot) in output_row.iter_mut().enumerate() {
            let mut total = Rational::ZERO;
            for (kernel_row, weights) in kernel.iter().enumerate() {
                let Some(source_row) = (row + center_row).checked_sub(kernel_row) else {
                    continue;
                };
                if source_row >= height {
                    continue;
                }
                for (kernel_column, weight) in weights.iter().enumerate() {
                    let Some(source_column) = (column + center_column).checked_sub(kernel_column)
                    else {
                        continue;
                    };
                    if source_column < width {
                        let product = matrix[source_row][source_column].multiply_number(weight);
                        total = total.add_number(&product);
                    }
                }
            }
            *slot = total;
        }
    }
    Ok(build_number_matrix(output))
}

/// Like scipy's lfilter: a[0]*y[n] = sum b[k]*x[n-k] - sum a[k]*y[n-k] for k >= 1.
pub fn filter_vector(
    numerator: &Value,
    denominator: &Value,
    vector: &Value,
) -> Result<Value, String> {
    let (b, a) = (
        read_number_vector(numerator)?,
        read_number_vector(denominator)?,
    );
    let input = read_number_vector(vector)?;
    if b.is_empty() || a.is_empty() || a[0] == Rational::ZERO {
        return Err("expected b and a with a first number in a that is not 0".to_string());
    }
    let mut output: Vec<Rational> = Vec::with_capacity(input.len());
    for position in 0..input.len() {
        let mut total = Rational::ZERO;
        for (shift, weight) in b.iter().enumerate().take(position + 1) {
            total = total.add_number(&weight.multiply_number(&input[position - shift]));
        }
        for (shift, weight) in a.iter().enumerate().skip(1).take(position) {
            total = total.subtract_number(&weight.multiply_number(&output[position - shift]));
        }
        output.push(total.divide_number(&a[0])?);
    }
    Ok(build_number_vector(output))
}
