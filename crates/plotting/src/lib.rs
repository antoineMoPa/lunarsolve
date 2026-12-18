//! Plots for lunarsolve: curves, contours, surfaces, GLSL for the graphics card, and cellular
//! automata. Formulas become floats through lunarsolve-kernels.

pub mod automata;
pub mod plot;
pub mod plotting;

pub use automata::NATIVES;
