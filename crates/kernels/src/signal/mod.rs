//! Signal processing in Rust: FFT, filters, and loading images and sounds.
//!
//! Vectors and matrices are math lists of exact numbers. The FFT computes in f64 and rounds
//! its results to 1e-9, so fft([1, 0, 0, 0]) is exactly [1, 1, 1, 1]. Filters stay exact.

pub mod fft;
pub mod filters;
pub mod media_files;
pub mod values;

use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

/// Checks the count of arguments, and names the function in errors as programs call it:
/// signal-load-image fails as load_image.
fn call_signal<const COUNT: usize>(
    name: &str,
    arguments: &[Value],
    compute: impl Fn(&[Value; COUNT]) -> Result<Value, String>,
) -> Result<Value, String> {
    let program_name = name.trim_start_matches("signal-").replace('-', "_");
    let arguments: &[Value; COUNT] = arguments
        .try_into()
        .map_err(|_| format!("{program_name}: wrong number of arguments ({})", arguments.len()))?;
    compute(arguments).map_err(|message| format!("{program_name}: {message}"))
}

/// The functions lib/signal.lisp calls.
pub static NATIVES: [NativeFunction; 10] = [
    NativeFunction { name: "signal-fft", call: |a| call_signal("signal-fft", a, |[v]| fft::transform_vector(v, false)) },
    NativeFunction { name: "signal-ifft", call: |a| call_signal("signal-ifft", a, |[v]| fft::transform_vector(v, true)) },
    NativeFunction { name: "signal-fft2", call: |a| call_signal("signal-fft2", a, |[m]| fft::transform_matrix(m, false)) },
    NativeFunction { name: "signal-ifft2", call: |a| call_signal("signal-ifft2", a, |[m]| fft::transform_matrix(m, true)) },
    NativeFunction { name: "signal-convolve", call: |a| call_signal("signal-convolve", a, |[v, k]| filters::convolve_vectors(v, k)) },
    NativeFunction { name: "signal-convolve2d", call: |a| call_signal("signal-convolve2d", a, |[m, k]| filters::convolve_matrices(m, k)) },
    NativeFunction { name: "signal-filter", call: |a| call_signal("signal-filter", a, |[b, d, v]| filters::filter_vector(b, d, v)) },
    NativeFunction { name: "signal-load-image", call: |a| call_signal("signal-load-image", a, |[p]| media_files::load_image(p, false)) },
    NativeFunction { name: "signal-load-image-rgb", call: |a| call_signal("signal-load-image-rgb", a, |[p]| media_files::load_image(p, true)) },
    NativeFunction { name: "signal-load-sound", call: |a| call_signal("signal-load-sound", a, |[p]| media_files::load_sound(p)) },
];
