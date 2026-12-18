//! Cellular automata and the bit explorer: `automaton`, `life` and `bitplot`.
//!
//! - `elementary`: a Wolfram rule, computed here and shown as an image.
//! - `life`: the start and the rule of a Game of Life that the page runs on the graphics card.
//! - `bitplot`: turns a formula of the integers i, j and t into a GLSL integer condition.

pub mod bitplot;
pub mod elementary;
pub mod life;

use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

fn expect_count<const COUNT: usize>(arguments: &[Value]) -> Result<&[Value; COUNT], String> {
    arguments.try_into().map_err(|_| format!("wrong number of arguments ({})", arguments.len()))
}

/// The functions lib/automata.lisp calls.
pub static NATIVES: [NativeFunction; 3] = [
    // (automata-build-automaton rule width steps) -> (image matrix)
    NativeFunction { name: "automata-build-automaton", call: |arguments| {
        let [rule, width, steps] = expect_count(arguments)?;
        elementary::build_automaton_image(rule, width, steps)
    } },
    // (automata-check-life start rule) -> (life start rule)
    NativeFunction { name: "automata-check-life", call: |arguments| {
        let [start, rule] = expect_count(arguments)?;
        life::check_life(start, rule)
    } },
    // (automata-compile-bitplot tree view) -> (bitplot text glsl i j size)
    NativeFunction { name: "automata-compile-bitplot", call: |arguments| {
        let [tree, view] = expect_count(arguments)?;
        bitplot::compile_bitplot(tree, view)
    } },
];
