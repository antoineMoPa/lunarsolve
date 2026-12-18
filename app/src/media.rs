//! What programs show besides formulas and plots: images, sounds, and any picture a lisp domain
//! describes as plain data (quantum states, automata, circuits). This hub only routes them.

use serde_json::{json, Value as Json};

use crate::json::convert_value_to_json;
use lunarsolve_kernels::signal::media_files::{encode_base64, encode_wav, read_picture, Picture};
use lunarsolve_kernels::signal::values::read_number_vector;
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

/// What `show_image` and `play_sound` ask the page to show.
pub enum Media {
    /// One channel (gray) or three (red, green, blue), row by row, 0 to 255.
    Image {
        width: usize,
        height: usize,
        channels: usize,
        pixels: Vec<u8>,
    },
    Sound {
        rate: u32,
        samples: Vec<f64>,
    },
    /// (picture data): any picture a lisp domain describes as plain data. The page reads
    /// data["kind"]; data["text"] describes it in the terminal.
    Picture(Json),
}

impl Media {
    /// Reads (image matrix) or (image (matrix matrix matrix)), and (sound rate vector).
    pub fn read_value(value: &Value) -> Result<Media, String> {
        let Value::List(items) = value else {
            return Err(format!("unknown output {value}"));
        };
        match &items.copy_to_vec()[..] {
            [Value::Symbol(kind), picture] if &**kind == "image" => {
                let Picture { width, height, channels, pixels } = read_picture(picture)?;
                Ok(Media::Image { width, height, channels, pixels })
            }
            [Value::Symbol(kind), Value::Number(rate), samples] if &**kind == "sound" => {
                let rate = rate
                    .to_index()
                    .filter(|rate| (1..=384_000).contains(rate))
                    .ok_or("the sample rate must be a whole number of Hz, like 44100")?;
                let samples = read_number_vector(samples)?;
                Ok(Media::Sound {
                    rate: rate as u32,
                    samples: samples.iter().map(Rational::to_float).collect(),
                })
            }
            [Value::Symbol(kind), data] if &**kind == "picture" => {
                let data = convert_value_to_json(data)?;
                if !data["kind"].is_string() {
                    return Err("a picture needs a \"kind\" text".to_string());
                }
                Ok(Media::Picture(data))
            }
            _ => Err(format!("unknown output {value}")),
        }
    }

    /// A short text for the terminal.
    pub fn describe_as_text(&self) -> String {
        match self {
            Media::Image {
                width,
                height,
                channels,
                ..
            } => {
                let colors = if *channels == 3 { "color" } else { "gray" };
                format!("image {width}x{height} ({colors})")
            }
            Media::Sound { rate, samples } => {
                format!("sound {} samples at {rate} Hz", samples.len())
            }
            Media::Picture(data) => data["text"]
                .as_str()
                .map_or_else(|| data["kind"].as_str().unwrap_or("picture").to_string(), str::to_string),
        }
    }

    /// What engine_client.ts reads: pixels and WAV files travel as base64.
    pub fn describe_as_json(&self) -> Json {
        match self {
            Media::Image {
                width,
                height,
                channels,
                pixels,
            } => json!({
                "kind": "image", "width": width, "height": height, "channels": channels,
                "pixels": encode_base64(pixels),
            }),
            Media::Sound { rate, samples } => json!({
                "kind": "sound", "rate": rate, "count": samples.len(),
                "wav": encode_base64(&encode_wav(*rate, samples)),
            }),
            Media::Picture(data) => data.clone(),
        }
    }
}

