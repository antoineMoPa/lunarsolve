//! Cellular automata and the bit explorer: `automaton`, `life` and `bitplot`.
//!
//! - `elementary`: a Wolfram rule, computed here and shown as an image.
//! - `life`: the start and the rule of a Game of Life that the page runs on the graphics card.
//! - `bitplot`: turns a formula of the integers i, j and t into a GLSL integer condition.

pub mod bitplot;
pub mod elementary;
pub mod life;

use crate::value::Value;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum AutomataFunction {
    /// (automata-build-automaton rule width steps) -> (image matrix)
    BuildAutomaton,
    /// (automata-check-life start rule) -> (life start rule)
    CheckLife,
    /// (automata-compile-bitplot tree view) -> (bitplot text glsl i j size)
    CompileBitplot,
}

const NAMES: [(&str, AutomataFunction); 3] = [
    ("automata-build-automaton", AutomataFunction::BuildAutomaton),
    ("automata-check-life", AutomataFunction::CheckLife),
    ("automata-compile-bitplot", AutomataFunction::CompileBitplot),
];

impl AutomataFunction {
    pub fn find_by_name(name: &str) -> Option<AutomataFunction> {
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
        match (self, arguments) {
            (AutomataFunction::BuildAutomaton, [rule, width, steps]) => {
                elementary::build_automaton_image(rule, width, steps)
            }
            (AutomataFunction::CheckLife, [start, rule]) => life::check_life(start, rule),
            (AutomataFunction::CompileBitplot, [tree, view]) => bitplot::compile_bitplot(tree, view),
            _ => Err(format!("wrong number of arguments ({})", arguments.len())),
        }
    }
}
