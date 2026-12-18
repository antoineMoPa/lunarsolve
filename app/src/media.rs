//! What programs show besides formulas and plots: images, sounds, automata, quantum pictures,
//! circuits. Each domain crate describes its own picture; this hub only routes them.

use serde_json::{json, Value as Json};

use lunarsolve_circuits::scope::ScopePicture;
use lunarsolve_kernels::signal::media_files::{encode_base64, encode_wav, read_picture, Picture};
use lunarsolve_kernels::signal::values::read_number_vector;
use lunarsolve_plotting::automata::bitplot::describe_bitplot_as_json;
use lunarsolve_plotting::automata::life::LifeStart;
use lunarsolve_quantum::QuantumPicture;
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
    /// A Game of Life that the page runs on the graphics card.
    Life(LifeStart),
    /// A formula of i, j and t that the page draws pixel by pixel on the graphics card.
    Bitplot(Json),
    /// Bloch spheres, probability bars or a circuit, from lib/quantum.lisp.
    Quantum(QuantumPicture),
    /// Schematics, scopes and constellations, from lib/circuits.lisp and lib/modulation.lisp.
    Circuit(ScopePicture),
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
            [Value::Symbol(kind), ..] if &**kind == "life" => LifeStart::read_value(value).map(Media::Life),
            [Value::Symbol(kind), ..] if &**kind == "bitplot" => {
                describe_bitplot_as_json(value).map(Media::Bitplot)
            }
            [Value::Symbol(kind), ..] if &**kind == "quantum" => {
                QuantumPicture::read_value(value).map(Media::Quantum)
            }
            [Value::Symbol(kind), ..]
                if matches!(&**kind, "schematic" | "scope" | "scope-signals" | "constellation" | "part" | "probe" | "wave") =>
            {
                ScopePicture::read_value(value).map(Media::Circuit)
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
            Media::Life(start) => start.describe_as_text(),
            Media::Bitplot(description) => {
                format!("bitplot {}", description["text"].as_str().unwrap_or(""))
            }
            Media::Quantum(picture) => picture.describe_as_text(),
            Media::Circuit(picture) => picture.describe_as_text(),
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
            Media::Life(start) => start.describe_as_json(),
            Media::Bitplot(description) => description.clone(),
            Media::Quantum(picture) => picture.describe_as_json(),
            Media::Circuit(picture) => picture.describe_as_json(),
        }
    }
}

