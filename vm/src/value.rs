use std::cell::RefCell;
use std::fmt;
use std::rc::Rc;

use crate::bytecode::Prototype;
use crate::list::List;
use crate::native::Native;
use crate::rational::Rational;

/// Code and data share this type: `'(/ 1 x)` is a List holding Symbol, Number, Symbol.
/// The algebra system will rewrite these lists.
#[derive(Debug, Clone)]
pub enum Value {
    Nothing,
    Boolean(bool),
    Number(Rational),
    Symbol(Rc<str>),
    /// Characters rather than UTF-8 bytes, so a parser reads any position directly.
    Text(Rc<[char]>),
    List(List),
    /// A packed vector of decimals, for waves and samples: fast, not exact. Lisp builds and
    /// combines them with the float natives of the kernels crate.
    Floats(Rc<[f64]>),
    Native(Native),
    Function(Rc<Function>),
}

/// A variable's storage, empty until its `define` runs. Closures share the cells they capture.
pub type Cell = Rc<RefCell<Option<Value>>>;

/// Compiled code plus the variables it captured.
#[derive(Debug)]
pub struct Function {
    pub prototype: Rc<Prototype>,
    pub captures: Vec<Cell>,
}

impl Value {
    pub fn build_text(text: &str) -> Value {
        Value::Text(text.chars().collect())
    }

    /// Like `to_string`, but a text comes out without quotes.
    pub fn format_for_reading(&self) -> String {
        match self {
            Value::Text(characters) => characters.iter().collect(),
            other => other.to_string(),
        }
    }
}

impl PartialEq for Value {
    fn eq(&self, other: &Self) -> bool {
        match (self, other) {
            (Value::Nothing, Value::Nothing) => true,
            (Value::Boolean(a), Value::Boolean(b)) => a == b,
            (Value::Number(a), Value::Number(b)) => a == b,
            (Value::Symbol(a), Value::Symbol(b)) => a == b,
            (Value::Text(a), Value::Text(b)) => a == b,
            (Value::List(a), Value::List(b)) => a == b,
            (Value::Floats(a), Value::Floats(b)) => a == b,
            (Value::Native(a), Value::Native(b)) => a == b,
            (Value::Function(a), Value::Function(b)) => Rc::ptr_eq(a, b),
            _ => false,
        }
    }
}

/// Writes a value the way source code spells it, so texts keep their quotes.
impl fmt::Display for Value {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match self {
            Value::Nothing => write!(f, "nothing"),
            Value::Boolean(boolean) => write!(f, "{boolean}"),
            Value::Number(number) => write!(f, "{number}"),
            Value::Symbol(name) => write!(f, "{name}"),
            Value::Text(characters) => {
                write!(f, "\"")?;
                for character in characters.iter() {
                    match character {
                        '\n' => write!(f, "\\n")?,
                        '"' | '\\' => write!(f, "\\{character}")?,
                        _ => write!(f, "{character}")?,
                    }
                }
                write!(f, "\"")
            }
            Value::List(items) => {
                write!(f, "(")?;
                for (index, item) in items.iterate_items().enumerate() {
                    if index > 0 {
                        write!(f, " ")?;
                    }
                    write!(f, "{item}")?;
                }
                write!(f, ")")
            }
            Value::Floats(numbers) => {
                write!(f, "(floats")?;
                for number in numbers.iter() {
                    write!(f, " {number}")?;
                }
                write!(f, ")")
            }
            Value::Native(native) => write!(f, "<native {}>", native.get_name()),
            Value::Function(function) => write!(f, "<function {}>", function.prototype.name),
        }
    }
}
