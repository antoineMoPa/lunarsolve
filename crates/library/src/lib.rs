//! The files of /lib, built into the executable so that it runs from anywhere.
//!
//! A crate of its own: editing a lisp file rebuilds only this crate and the app.

use std::path::{Path, PathBuf};

const BUILT_IN_DIRECTORY: &str = "<built-in>";

macro_rules! include_library {
    ($($name:literal),* $(,)?) => {
        [$(($name, include_str!(concat!("../../../lib/", $name)))),*]
    };
}

const FILES: [(&str, &str); 45] = include_library![
    "activations.lisp",
    "automata.lisp",
    "bode.lisp",
    "calculus.math",
    "circuit_equations.lisp",
    "circuit_pictures.lisp",
    "circuits.lisp",
    "complex.lisp",
    "complex_plots.lisp",
    "discrete.lisp",
    "docs.lisp",
    "eigen.lisp",
    "elimination.lisp",
    "filter_design.lisp",
    "formatter.lisp",
    "geometry.lisp",
    "geometry_measures.lisp",
    "geometry_pictures.lisp",
    "geometry_proofs.lisp",
    "integrals.math",
    "latex.lisp",
    "library.lisp",
    "list_tools.lisp",
    "lists.lisp",
    "math.lisp",
    "matrices.lisp",
    "modulation.lisp",
    "numeric.lisp",
    "parser.lisp",
    "plots.lisp",
    "point_sets.lisp",
    "quantum.lisp",
    "quantum_pictures.lisp",
    "simplify.lisp",
    "solve.lisp",
    "semiconductors.lisp",
    "series.math",
    "shapes.lisp",
    "signal.lisp",
    "simplify.math",
    "steady_state.lisp",
    "tokenizer.lisp",
    "transfer.lisp",
    "transforms.math",
    "translator.lisp",
];

pub fn build_main_path() -> PathBuf {
    Path::new(BUILT_IN_DIRECTORY).join("math.lisp")
}

/// Returns None for a path outside the built-in directory, or for an unknown file.
pub fn find_built_in_file(path: &Path) -> Option<&'static str> {
    let name = path.strip_prefix(BUILT_IN_DIRECTORY).ok()?.to_str()?;
    FILES
        .iter()
        .find(|(known, _)| *known == name)
        .map(|(_, text)| *text)
}
