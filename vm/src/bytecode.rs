use std::fmt::Write;
use std::rc::Rc;

use crate::native::Native;
use crate::value::Value;

/// Where a variable lives, as seen from the running function.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Variable {
    Local(usize),
    Capture(usize),
    Global(usize),
}

/// Every expression compiles to instructions that leave exactly one value on the stack.
#[derive(Debug, Clone)]
pub enum Instruction {
    Push(Value),
    Pop,
    Load(Variable),
    /// Pops a value into a variable.
    Define(Variable),
    /// Like Define, but fails if the variable has no value yet.
    Set(Variable),
    Jump(usize),
    /// Pops a boolean.
    JumpIfFalse(usize),
    MakeFunction(Rc<Prototype>),
    /// Pops the result and leaves the current function.
    Return,
    /// Pops the arguments, then the function below them.
    Call(usize),
    CallNative(Native, usize),
}

/// A function's compiled code, before it captures anything.
#[derive(Debug)]
pub struct Prototype {
    pub name: Rc<str>,
    pub parameter_count: usize,
    /// Parameters come first.
    pub local_names: Vec<Rc<str>>,
    pub capture_names: Vec<Rc<str>>,
    /// Where the enclosing function finds each captured variable.
    pub capture_sources: Vec<Variable>,
    pub code: Vec<Instruction>,
}

/// Messages show `math:x` as `x`. The math language prefixes its names so that they never
/// clash with the names of the lisp code around them.
pub fn drop_namespace(name: &str) -> &str {
    name.split_once(':')
        .map_or(name, |(_, short_name)| short_name)
}

/// Lists a function's instructions, then those of the functions inside it.
pub fn format_bytecode(prototype: &Prototype) -> String {
    let mut text = format!("{}:\n", prototype.name);
    let mut inner_functions = String::new();
    for (index, instruction) in prototype.code.iter().enumerate() {
        let description = match instruction {
            Instruction::Push(value) => format!("Push {value}"),
            Instruction::CallNative(native, count) => {
                format!("CallNative {} {count}", native.get_name())
            }
            Instruction::MakeFunction(inner) => {
                inner_functions.push_str(&format_bytecode(inner));
                format!("MakeFunction {}", inner.name)
            }
            other => format!("{other:?}"),
        };
        let _ = writeln!(text, "  {index:>3}  {description}");
    }
    text + &inner_functions
}
