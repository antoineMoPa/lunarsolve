//! Loading PNG images and WAV sounds into lists, and encoding pictures and sounds for the page.
//!
//! Images are shrunk until the longest side is at most 256 pixels, because lists of exact
//! numbers are slow. Sounds are mono and keep their first 65536 samples.

use std::io::BufReader;

use super::values::{
    build_number_matrix, build_number_vector, build_vector, expect_text, read_items,
    read_number_matrix,
};
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

pub const MAXIMUM_IMAGE_SIDE: usize = 256;
pub const MAXIMUM_SOUND_SAMPLES: usize = 65536;
/// Sound samples are rounded to this many parts of 1.
pub const SAMPLE_PRECISION: i64 = 1_000_000;

/// One channel (gray) or three (red, green, blue), row by row, 0 to 255.
pub struct Picture {
    pub width: usize,
    pub height: usize,
    pub channels: usize,
    pub pixels: Vec<u8>,
}

/// A matrix (gray) or 3 matrices (red, green, blue) as pixel bytes. A row may be packed floats.
pub fn read_picture(picture: &Value) -> Result<Picture, String> {
    let rows = read_items(picture, "a matrix of numbers 0 to 255")?;
    let is_color = rows
        .first()
        .and_then(|row| read_items(row, "").ok())
        .is_some_and(|first| matches!(first.first(), Some(Value::List(_)) | Some(Value::Floats(_))));
    let channels: Vec<Vec<Vec<f64>>> = if is_color {
        if rows.len() != 3 {
            return Err("a color image is a list of 3 matrices: red, green, blue".to_string());
        }
        rows.iter()
            .map(read_level_matrix)
            .collect::<Result<_, _>>()?
    } else {
        vec![read_level_matrix(picture)?]
    };
    let (height, width) = (channels[0].len(), channels[0][0].len());
    if channels
        .iter()
        .any(|channel| channel.len() != height || channel[0].len() != width)
    {
        return Err("the 3 matrices of a color image must have the same size".to_string());
    }
    let mut pixels = Vec::with_capacity(width * height * channels.len());
    for row in 0..height {
        for column in 0..width {
            for channel in &channels {
                let level = channel[row][column].round().clamp(0.0, 255.0);
                pixels.push(level as u8);
            }
        }
    }
    Ok(Picture { width, height, channels: channels.len(), pixels })
}

/// Rows of levels: each row a math vector of numbers, or packed floats.
fn read_level_matrix(matrix: &Value) -> Result<Vec<Vec<f64>>, String> {
    let rows = read_items(matrix, "a matrix like [[1, 2], [3, 4]]")?;
    if !rows.iter().any(|row| matches!(row, Value::Floats(_))) {
        return Ok(read_number_matrix(matrix)?
            .iter()
            .map(|row| row.iter().map(Rational::to_float).collect())
            .collect());
    }
    let rows: Vec<Vec<f64>> = rows
        .iter()
        .map(|row| match row {
            Value::Floats(levels) => Ok(levels.to_vec()),
            other => Ok(read_number_matrix(&build_vector(vec![other.clone()]))?.remove(0).iter().map(Rational::to_float).collect()),
        })
        .collect::<Result<_, String>>()?;
    let width = rows.first().map_or(0, Vec::len);
    if rows.is_empty() || width == 0 || rows.iter().any(|row| row.len() != width) {
        return Err("expected a matrix with rows of the same length".to_string());
    }
    Ok(rows)
}

/// Gray 0..255 as a matrix, or red, green and blue matrices.
pub fn load_image(path: &Value, is_color: bool) -> Result<Value, String> {
    let path = expect_text(path)?;
    let file = open_image_file(&path)?;
    let mut decoder = png::Decoder::new(BufReader::new(file));
    decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16);
    let describe = |error: png::DecodingError| format!("cannot read {path} as a PNG: {error}");
    let mut reader = decoder.read_info().map_err(describe)?;
    let size = reader
        .output_buffer_size()
        .ok_or("the image is too large")?;
    let mut data = vec![0; size];
    let info = reader.next_frame(&mut data).map_err(describe)?;
    let (width, height) = (info.width as usize, info.height as usize);
    let step = match info.color_type {
        png::ColorType::Grayscale => 1,
        png::ColorType::GrayscaleAlpha => 2,
        png::ColorType::Rgb => 3,
        png::ColorType::Rgba => 4,
        png::ColorType::Indexed => return Err("cannot read this PNG palette".to_string()),
    };
    let is_gray_source = step <= 2;
    let read_level = |x: usize, y: usize, channel: usize| -> f64 {
        let start = (y * width + x) * step;
        let pixel = &data[start..start + step];
        let value = |index: usize| f64::from(pixel[if is_gray_source { 0 } else { index }]);
        if is_color || is_gray_source {
            value(channel)
        } else {
            0.299 * value(0) + 0.587 * value(1) + 0.114 * value(2)
        }
    };
    let scale = (MAXIMUM_IMAGE_SIDE as f64 / width.max(height) as f64).min(1.0);
    let new_width = ((width as f64 * scale).round() as usize).max(1);
    let new_height = ((height as f64 * scale).round() as usize).max(1);
    let build_channel = |channel: usize| -> Vec<Vec<Rational>> {
        (0..new_height)
            .map(|row| {
                (0..new_width)
                    .map(|column| {
                        let level = average_block(
                            (
                                column * width / new_width,
                                ((column + 1) * width / new_width)
                                    .max(column * width / new_width + 1),
                            ),
                            (
                                row * height / new_height,
                                ((row + 1) * height / new_height)
                                    .max(row * height / new_height + 1),
                            ),
                            |x, y| read_level(x, y, channel),
                        );
                        Rational::from_count(level.round() as usize)
                    })
                    .collect()
            })
            .collect()
    };
    if is_color {
        Ok(build_vector(
            (0..3)
                .map(|channel| build_number_matrix(build_channel(channel)))
                .collect(),
        ))
    } else {
        Ok(build_number_matrix(build_channel(0)))
    }
}

fn average_block(
    columns: (usize, usize),
    rows: (usize, usize),
    read_level: impl Fn(usize, usize) -> f64,
) -> f64 {
    let mut total = 0.0;
    for y in rows.0..rows.1 {
        for x in columns.0..columns.1 {
            total += read_level(x, y);
        }
    }
    total / ((columns.1 - columns.0) * (rows.1 - rows.0)) as f64
}

/// [sample rate, samples], mono, from -1 to 1.
pub fn load_sound(path: &Value) -> Result<Value, String> {
    let path = expect_text(path)?;
    let describe = |error: hound::Error| format!("cannot read {path} as a WAV: {error}");
    let mut reader = hound::WavReader::open(&path).map_err(describe)?;
    let spec = reader.spec();
    let channels = usize::from(spec.channels.max(1));
    let limit = MAXIMUM_SOUND_SAMPLES * channels;
    let values: Vec<f64> = match spec.sample_format {
        hound::SampleFormat::Float => reader
            .samples::<f32>()
            .take(limit)
            .map(|sample| sample.map(f64::from))
            .collect::<Result<_, _>>()
            .map_err(describe)?,
        hound::SampleFormat::Int => {
            let scale = 2f64.powi(i32::from(spec.bits_per_sample) - 1);
            reader
                .samples::<i32>()
                .take(limit)
                .map(|sample| sample.map(|level| f64::from(level) / scale))
                .collect::<Result<_, _>>()
                .map_err(describe)?
        }
    };
    let samples = values
        .chunks(channels)
        .map(|frame| {
            let level = (frame.iter().sum::<f64>() / frame.len() as f64).clamp(-1.0, 1.0);
            let scaled = (level * SAMPLE_PRECISION as f64).round() as i64;
            Rational::parse_literal(&format!("{scaled}/{SAMPLE_PRECISION}"))
                .unwrap_or(Rational::ZERO)
        })
        .collect();
    Ok(build_vector(vec![
        Value::Number(Rational::from_count(spec.sample_rate as usize)),
        build_number_vector(samples),
    ]))
}

/// A mono 16-bit WAV file.
pub fn encode_wav(rate: u32, samples: &[f64]) -> Vec<u8> {
    let data_size = (samples.len() * 2) as u32;
    let mut bytes = Vec::with_capacity(44 + data_size as usize);
    bytes.extend_from_slice(b"RIFF");
    bytes.extend_from_slice(&(36 + data_size).to_le_bytes());
    bytes.extend_from_slice(b"WAVEfmt ");
    bytes.extend_from_slice(&16u32.to_le_bytes());
    bytes.extend_from_slice(&1u16.to_le_bytes()); // PCM
    bytes.extend_from_slice(&1u16.to_le_bytes()); // mono
    bytes.extend_from_slice(&rate.to_le_bytes());
    bytes.extend_from_slice(&(rate * 2).to_le_bytes());
    bytes.extend_from_slice(&2u16.to_le_bytes());
    bytes.extend_from_slice(&16u16.to_le_bytes());
    bytes.extend_from_slice(b"data");
    bytes.extend_from_slice(&data_size.to_le_bytes());
    for sample in samples {
        let level = (sample.clamp(-1.0, 1.0) * 32767.0).round() as i16;
        bytes.extend_from_slice(&level.to_le_bytes());
    }
    bytes
}

pub fn encode_base64(bytes: &[u8]) -> String {
    const LETTERS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut text = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let group = (u32::from(chunk[0]) << 16)
            | (u32::from(*chunk.get(1).unwrap_or(&0)) << 8)
            | u32::from(*chunk.get(2).unwrap_or(&0));
        for position in 0..4 {
            if position <= chunk.len() {
                text.push(char::from(
                    LETTERS[(group >> (18 - 6 * position) & 63) as usize],
                ));
            } else {
                text.push('=');
            }
        }
    }
    text
}

#[cfg(not(target_arch = "wasm32"))]
fn open_image_file(path: &str) -> Result<std::fs::File, String> {
    std::fs::File::open(path).map_err(|error| format!("cannot open {path}: {error}"))
}

#[cfg(target_arch = "wasm32")]
fn open_image_file(_path: &str) -> Result<std::io::Empty, String> {
    Err("image files are not available in the browser".to_string())
}
