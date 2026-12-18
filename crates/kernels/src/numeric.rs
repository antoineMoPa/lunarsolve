//! Turns formulas into fast functions on floating point numbers, for plots only.
//! Everything else in the language stays exact.

use std::rc::Rc;
use std::sync::RwLock;

use lunarsolve_vm::value::Value;

/// A float function that formulas can call by name, like `sigmoid`. Other modules and crates
/// register theirs with `register_float_functions`; this compiler knows only basic math.
#[derive(Debug, Clone, Copy)]
pub enum FloatFunction {
    One(&'static str, fn(f64) -> f64),
    Two(&'static str, fn(f64, f64) -> f64),
}

impl FloatFunction {
    pub fn get_name(self) -> &'static str {
        match self {
            FloatFunction::One(name, _) | FloatFunction::Two(name, _) => name,
        }
    }
}

static FLOAT_FUNCTIONS: RwLock<Vec<FloatFunction>> = RwLock::new(Vec::new());

/// Adds functions for formulas to call. A name given twice keeps its first function.
pub fn register_float_functions(functions: &[FloatFunction]) {
    let mut known = FLOAT_FUNCTIONS.write().unwrap_or_else(|poisoned| poisoned.into_inner());
    for function in functions {
        if !known.iter().any(|old| old.get_name() == function.get_name()) {
            known.push(*function);
        }
    }
}

/// The registered function with that name, if any.
pub fn find_float_function(name: &str) -> Option<FloatFunction> {
    let known = FLOAT_FUNCTIONS.read().unwrap_or_else(|poisoned| poisoned.into_inner());
    known.iter().find(|function| function.get_name() == name).copied()
}

/// One step of a stack program.
#[derive(Debug, Clone, Copy)]
enum Step {
    Constant(f64),
    Variable(usize),
    /// The time `t` of an animated plot.
    Time,
    /// Adds up that many values.
    Add(usize),
    Multiply(usize),
    RaiseToInteger(i32),
    Raise,
    Apply(fn(f64) -> f64),
    Apply2(fn(f64, f64) -> f64),
}

pub struct NumericFunction {
    steps: Vec<Step>,
    stack: Vec<f64>,
    /// What the name `t` stands for. Plots set it for each frame.
    time: f64,
}

impl NumericFunction {
    /// The names give the order of the coordinates that `evaluate_at` receives.
    pub fn compile_formula(formula: &Value, names: &[Rc<str>]) -> Result<Self, String> {
        let mut steps = Vec::new();
        compile_steps(formula, names, &mut steps)?;
        Ok(NumericFunction {
            steps,
            stack: Vec::new(),
            time: 0.0,
        })
    }

    pub fn set_time(&mut self, time: f64) {
        self.time = time;
    }

    /// Returns NaN where the formula has no real value.
    pub fn evaluate_at(&mut self, point: &[f64]) -> f64 {
        let time = self.time;
        let stack = &mut self.stack;
        stack.clear();
        for step in &self.steps {
            let value = match *step {
                Step::Constant(number) => number,
                Step::Variable(index) => point[index],
                Step::Time => time,
                Step::Add(count) => stack.drain(stack.len() - count..).sum(),
                Step::Multiply(count) => stack.drain(stack.len() - count..).product(),
                Step::RaiseToInteger(exponent) => pop_number(stack).powi(exponent),
                Step::Raise => {
                    let exponent = pop_number(stack);
                    pop_number(stack).powf(exponent)
                }
                Step::Apply(function) => function(pop_number(stack)),
                Step::Apply2(function) => {
                    let second = pop_number(stack);
                    function(pop_number(stack), second)
                }
            };
            stack.push(value);
        }
        pop_number(stack)
    }
}

fn pop_number(stack: &mut Vec<f64>) -> f64 {
    stack.pop().expect("the compiler balances the stack")
}

fn compile_steps(formula: &Value, names: &[Rc<str>], steps: &mut Vec<Step>) -> Result<(), String> {
    let reject_formula = || format!("cannot plot {formula}");
    match formula {
        Value::Number(number) => steps.push(Step::Constant(number.to_float())),
        Value::Symbol(name) if &**name == "π" => {
            steps.push(Step::Constant(std::f64::consts::PI));
        }
        Value::Symbol(name) => {
            match names.iter().position(|known| known == name) {
                Some(index) => steps.push(Step::Variable(index)),
                None if &**name == "t" => steps.push(Step::Time),
                None => return Err(reject_formula()),
            }
        }
        Value::List(items) => {
            let items = items.copy_to_vec();
            let [Value::Symbol(operation), operands @ ..] = &items[..] else {
                return Err(reject_formula());
            };
            if let ("^", [base, Value::Number(exponent)]) = (&**operation, operands) {
                if let Some(exponent) = exponent.to_small_integer() {
                    compile_steps(base, names, steps)?;
                    steps.push(Step::RaiseToInteger(exponent));
                    return Ok(());
                }
            }
            for operand in operands {
                compile_steps(operand, names, steps)?;
            }
            steps.push(match (&**operation, operands.len()) {
                ("+", count) => Step::Add(count),
                ("*", count) => Step::Multiply(count),
                ("^", 2) => Step::Raise,
                ("sin", 1) => Step::Apply(f64::sin),
                ("cos", 1) => Step::Apply(f64::cos),
                ("exp", 1) => Step::Apply(f64::exp),
                ("ln", 1) => Step::Apply(f64::ln),
                ("abs", 1) => Step::Apply(f64::abs),
                ("atan", 1) => Step::Apply(f64::atan),
                ("tanh", 1) => Step::Apply(f64::tanh),
                ("sqrt", 1) => Step::Apply(f64::sqrt),
                ("tan", 1) => Step::Apply(f64::tan),
                (name, count) => match find_float_function(name) {
                    Some(FloatFunction::One(_, function)) if count == 1 => Step::Apply(function),
                    Some(FloatFunction::Two(_, function)) if count == 2 => Step::Apply2(function),
                    _ => return Err(format!("cannot plot {name}: it has no numeric value")),
                },
            });
        }
        _ => return Err(reject_formula()),
    }
    Ok(())
}
