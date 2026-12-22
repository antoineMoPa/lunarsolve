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

const FILES: [(&str, &str); 86] = include_library![
    "activations.lisp",
    "amount_distributions.lisp",
    "automata.lisp",
    "bar_plots.lisp",
    "bode.lisp",
    "calculus.math",
    "circuit_equations.lisp",
    "circuit_parts.lisp",
    "circuit_pictures.lisp",
    "circuits.lisp",
    "combinatorics.lisp",
    "complex.lisp",
    "complex_plots.lisp",
    "data_values.lisp",
    "definite_integrals.lisp",
    "discrete.lisp",
    "distributions.lisp",
    "docs.lisp",
    "eigen.lisp",
    "elimination.lisp",
    "filter_design.lisp",
    "finance.lisp",
    "fitting.lisp",
    "formatter.lisp",
    "functions.lisp",
    "gamma_shares.lisp",
    "geometry.lisp",
    "geometry_measures.lisp",
    "geometry_pictures.lisp",
    "geometry_proofs.lisp",
    "graph_pictures.lisp",
    "graphs.lisp",
    "grid_maps.lisp",
    "grid_search.lisp",
    "groups.lisp",
    "harmonics.lisp",
    "heatmaps.lisp",
    "inequalities.lisp",
    "integrals.math",
    "knots.lisp",
    "latex.lisp",
    "library.lisp",
    "limits.lisp",
    "list_tools.lisp",
    "lists.lisp",
    "logic.lisp",
    "real_quantifiers.lisp",
    "logic_simplify.lisp",
    "math.lisp",
    "matrices.lisp",
    "minimum_search.lisp",
    "modulation.lisp",
    "numeric.lisp",
    "operating_point.lisp",
    "optimization.lisp",
    "options.lisp",
    "parser.lisp",
    "persistence.lisp",
    "plots.lisp",
    "point_sets.lisp",
    "polynomials.lisp",
    "projections.lisp",
    "quantum.lisp",
    "quantum_pictures.lisp",
    "random_totals.lisp",
    "regression.lisp",
    "robotics.lisp",
    "semiconductors.lisp",
    "series.math",
    "sets.lisp",
    "shapes.lisp",
    "signal.lisp",
    "simplify.lisp",
    "simplify.math",
    "sliders.lisp",
    "solve.lisp",
    "statistics.lisp",
    "steady_state.lisp",
    "sums.lisp",
    "tokenizer.lisp",
    "topology.lisp",
    "transfer.lisp",
    "transforms.math",
    "translator.lisp",
    "vector_calculus.lisp",
    "vectors.lisp",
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
