//! Checks the loading of images and sounds, and the media they show. The FFT and the filters are
//! in tests/math/signal.lisp.

use std::fs::File;
use std::io::BufWriter;
use std::path::{Path, PathBuf};

use lunarsolve::session::{Output, Session};
use lunarsolve::media::Media;

/// Runs one cell and returns what it shows, one text per output. Errors come back as text.
fn run_math(source: &str) -> Vec<String> {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(source);
    let mut shown: Vec<String> = result
        .outputs
        .iter()
        .map(|output| match output {
            Output::Formula { text, .. } | Output::Text(text) => text.clone(),
            Output::Media(media) => media.describe_as_text(),
            Output::Plot(_) => "plot".to_string(),
        })
        .collect();
    shown.extend(result.error.map(|error| error.message));
    shown
}

fn run_one(source: &str) -> String {
    run_math(source).pop().unwrap()
}

fn make_temporary_folder(name: &str) -> PathBuf {
    let folder = std::env::temp_dir().join(format!("lunarsolve-signal-{name}"));
    std::fs::create_dir_all(&folder).unwrap();
    folder
}

fn write_png(path: &Path, width: u32, height: u32, color: png::ColorType, data: &[u8]) {
    let mut encoder = png::Encoder::new(BufWriter::new(File::create(path).unwrap()), width, height);
    encoder.set_color(color);
    encoder.set_depth(png::BitDepth::Eight);
    encoder
        .write_header()
        .unwrap()
        .write_image_data(data)
        .unwrap();
}

#[test]
fn loads_a_color_png_in_gray_and_rgb() {
    let path = make_temporary_folder("rgb").join("pixels.png");
    // Two pixels: pure red and pure white.
    write_png(
        &path,
        2,
        1,
        png::ColorType::Rgb,
        &[255, 0, 0, 255, 255, 255],
    );
    let path = path.display();
    assert_eq!(run_one(&format!("load_image(\"{path}\")")), "[[76, 255]]");
    assert_eq!(
        run_one(&format!("load_image_rgb(\"{path}\")")),
        "[[[255, 255]], [[0, 255]], [[0, 255]]]"
    );
}

#[test]
fn shrinks_a_large_png() {
    let path = make_temporary_folder("large").join("large.png");
    let data: Vec<u8> = (0..600 * 300)
        .map(|index| (index % 600 / 3) as u8)
        .collect();
    write_png(&path, 600, 300, png::ColorType::Grayscale, &data);
    let source = format!(
        "m = load_image(\"{}\")\n[length(m), length(m[1])]",
        path.display()
    );
    assert_eq!(run_one(&source), "[128, 256]");
}

#[test]
fn loads_a_wav_sound() {
    let path = make_temporary_folder("wav").join("tone.wav");
    let spec = hound::WavSpec {
        channels: 1,
        sample_rate: 8000,
        bits_per_sample: 16,
        sample_format: hound::SampleFormat::Int,
    };
    let mut writer = hound::WavWriter::create(&path, spec).unwrap();
    for level in [0i16, 16384, -16384, 0] {
        writer.write_sample(level).unwrap();
    }
    writer.finalize().unwrap();
    let source = format!("load_sound(\"{}\")", path.display());
    assert_eq!(run_one(&source), "[8000, [0, 1/2, -1/2, 0]]");
}

#[test]
fn shows_images_and_sounds() {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell("show_image([[0, 128], [255, 64], [1, 2]])");
    let Some(Output::Media(Media::Image {
        width,
        height,
        channels,
        pixels,
    })) = result.outputs.into_iter().next()
    else {
        panic!("no image: {:?}", result.error);
    };
    assert_eq!((width, height, channels), (2, 3, 1));
    assert_eq!(pixels, [0, 128, 255, 64, 1, 2]);

    let result = session.run_cell("show_image([[[255]], [[0]], [[0]]])");
    let Some(Output::Media(Media::Image {
        channels, pixels, ..
    })) = result.outputs.into_iter().next()
    else {
        panic!("no color image");
    };
    assert_eq!((channels, pixels), (3, vec![255, 0, 0]));

    let result = session.run_cell("play_sound([0, 1/2, -1/2], 8000)");
    let Some(Output::Media(Media::Sound { rate, samples })) = result.outputs.into_iter().next()
    else {
        panic!("no sound");
    };
    assert_eq!((rate, samples), (8000, vec![0.0, 0.5, -0.5]));
}
