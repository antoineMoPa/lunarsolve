//! Plots for lunarsolve: curves, contours, surfaces, and GLSL for the graphics card. Formulas
//! become floats through lunarsolve-kernels.

pub mod integer_glsl;
pub mod plot;
pub mod plotting;

pub use integer_glsl::NATIVES;
