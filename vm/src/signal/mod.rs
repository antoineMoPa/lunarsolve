//! Signal processing in Rust: FFT, filters, and loading images and sounds.
//!
//! Vectors and matrices are math lists of exact numbers. The FFT computes in f64 and rounds
//! its results to 1e-9, so fft([1, 0, 0, 0]) is exactly [1, 1, 1, 1]. Filters stay exact.

pub mod fft;
pub mod filters;
pub mod media;
pub mod values;

use crate::value::Value;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum SignalFunction {
    Fft,
    InverseFft,
    Fft2,
    InverseFft2,
    Convolve,
    Convolve2d,
    Filter,
    LoadImage,
    LoadImageRgb,
    LoadSound,
    DescribeMedia,
}

const NAMES: [(&str, SignalFunction); 11] = [
    ("signal-fft", SignalFunction::Fft),
    ("signal-ifft", SignalFunction::InverseFft),
    ("signal-fft2", SignalFunction::Fft2),
    ("signal-ifft2", SignalFunction::InverseFft2),
    ("signal-convolve", SignalFunction::Convolve),
    ("signal-convolve2d", SignalFunction::Convolve2d),
    ("signal-filter", SignalFunction::Filter),
    ("signal-load-image", SignalFunction::LoadImage),
    ("signal-load-image-rgb", SignalFunction::LoadImageRgb),
    ("signal-load-sound", SignalFunction::LoadSound),
    ("signal-describe-media", SignalFunction::DescribeMedia),
];

impl SignalFunction {
    pub fn find_by_name(name: &str) -> Option<SignalFunction> {
        NAMES
            .iter()
            .find(|(known, _)| *known == name)
            .map(|(_, function)| *function)
    }

    pub fn get_name(self) -> &'static str {
        NAMES
            .iter()
            .find(|(_, known)| *known == self)
            .map_or("?", |(name, _)| name)
    }

    pub fn call_with(self, arguments: &[Value]) -> Result<Value, String> {
        use SignalFunction::*;
        match (self, arguments) {
            (Fft, [vector]) => fft::transform_vector(vector, false),
            (InverseFft, [vector]) => fft::transform_vector(vector, true),
            (Fft2, [matrix]) => fft::transform_matrix(matrix, false),
            (InverseFft2, [matrix]) => fft::transform_matrix(matrix, true),
            (Convolve, [vector, kernel]) => filters::convolve_vectors(vector, kernel),
            (Convolve2d, [matrix, kernel]) => filters::convolve_matrices(matrix, kernel),
            (Filter, [numerator, denominator, vector]) => {
                filters::filter_vector(numerator, denominator, vector)
            }
            (LoadImage, [path]) => media::load_image(path, false),
            (LoadImageRgb, [path]) => media::load_image(path, true),
            (LoadSound, [path]) => media::load_sound(path),
            (DescribeMedia, [media]) => {
                let media = media::Media::read_value(media)?;
                Ok(Value::build_text(&media.describe_as_text()))
            }
            _ => Err(format!(
                "{}: wrong number of arguments ({})",
                self.get_name(),
                arguments.len()
            )),
        }
    }
}
