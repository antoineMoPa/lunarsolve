//! The stack machine that runs bytecode.

use std::path::Path;
use std::rc::Rc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

use crate::bytecode::{drop_namespace, Instruction, Prototype, Variable};
use crate::compiler::compile_program;
use crate::error::Error;
use crate::loader::Loader;
use crate::native::{expect_arguments, expect_boolean, Native};
use crate::value::{Cell, Function, Value};

const MAXIMUM_CALL_DEPTH: usize = 100_000;

/// Keeps the globals between programs.
#[derive(Default)]
pub struct Machine {
    global_names: Vec<Rc<str>>,
    globals: Vec<Cell>,
    /// The values of the globals when the library finished loading, for `clear`.
    remembered_globals: Vec<Option<Value>>,
    stop_flag: Arc<AtomicBool>,
}

/// One running function call.
struct Frame {
    function: Rc<Function>,
    locals: Vec<Cell>,
    next_instruction: usize,
    /// The stack size when the call started.
    stack_start: usize,
}

impl Machine {
    /// Another thread can set the flag to stop the running program.
    pub fn get_stop_flag(&self) -> Arc<AtomicBool> {
        self.stop_flag.clone()
    }

    /// Returns the value of the last expression.
    pub fn run_source(&mut self, source: &str) -> Result<Value, Error> {
        let expressions = Loader::default().load_source(source, Path::new(""))?;
        self.run_expressions(&expressions)
    }

    pub fn run_file(&mut self, path: &Path) -> Result<Value, Error> {
        self.run_expressions(&Loader::default().load_file(path)?)
    }

    pub fn compile_file(&mut self, path: &Path) -> Result<Prototype, Error> {
        compile_program(&Loader::default().load_file(path)?, &mut self.global_names)
    }

    pub fn run_expressions(&mut self, expressions: &[Value]) -> Result<Value, Error> {
        let prototype = compile_program(expressions, &mut self.global_names)?;
        self.run_prototype(prototype).map_err(Error::Run)
    }

    fn run_prototype(&mut self, prototype: Prototype) -> Result<Value, String> {
        self.globals
            .resize_with(self.global_names.len(), Cell::default);
        let program = Rc::new(Function {
            prototype: Rc::new(prototype),
            captures: Vec::new(),
        });
        let mut stack: Vec<Value> = Vec::new();
        let mut frames = vec![build_frame(program, Vec::new(), 0)?];

        while let Some(frame) = frames.last_mut() {
            let function = frame.function.clone();
            let Some(instruction) = function.prototype.code.get(frame.next_instruction) else {
                // The end of the code returns: the result is already on the stack.
                frames.pop();
                continue;
            };
            frame.next_instruction += 1;

            match instruction {
                Instruction::Push(value) => stack.push(value.clone()),
                Instruction::Pop => {
                    pop_value(&mut stack);
                }
                Instruction::Load(variable) => {
                    let value = self.find_cell(frame, *variable).borrow().clone();
                    stack.push(value.ok_or_else(|| self.describe_missing_value(frame, *variable))?);
                }
                Instruction::Define(variable) => {
                    let value = pop_value(&mut stack);
                    self.find_cell(frame, *variable).replace(Some(value));
                }
                Instruction::Set(variable) => {
                    let value = pop_value(&mut stack);
                    let previous = self.find_cell(frame, *variable).replace(Some(value));
                    if previous.is_none() {
                        self.find_cell(frame, *variable).replace(None);
                        return Err(self.describe_missing_value(frame, *variable));
                    }
                }
                Instruction::Jump(target) => {
                    self.check_stop_flag()?;
                    frame.next_instruction = *target;
                }
                Instruction::JumpIfFalse(target) => {
                    if !expect_boolean(&pop_value(&mut stack))? {
                        frame.next_instruction = *target;
                    }
                }
                Instruction::MakeFunction(prototype) => {
                    let captures = prototype
                        .capture_sources
                        .iter()
                        .map(|source| self.find_cell(frame, *source).clone())
                        .collect();
                    let prototype = prototype.clone();
                    stack.push(Value::Function(Rc::new(Function {
                        prototype,
                        captures,
                    })));
                }
                Instruction::Return => {
                    let result = pop_value(&mut stack);
                    stack.truncate(frame.stack_start);
                    stack.push(result);
                    frames.pop();
                }
                Instruction::CallNative(native, count) => {
                    let first_argument = stack.len() - count;
                    let result = self.call_native(*native, &stack[first_argument..])?;
                    stack.truncate(first_argument);
                    stack.push(result);
                }
                Instruction::Call(count) => {
                    self.check_stop_flag()?;
                    let arguments = stack.split_off(stack.len() - count);
                    match pop_value(&mut stack) {
                        Value::Native(native) => {
                            stack.push(self.call_native(native, &arguments)?);
                        }
                        Value::Function(callee) => {
                            if frames.len() >= MAXIMUM_CALL_DEPTH {
                                return Err(format!("more than {MAXIMUM_CALL_DEPTH} nested calls"));
                            }
                            frames.push(build_frame(callee, arguments, stack.len())?);
                        }
                        other => return Err(format!("{other} is not a function")),
                    }
                }
            }
        }
        Ok(pop_value(&mut stack))
    }

    /// Programs that never end repeat a jump or a call, so checking there is enough.
    fn check_stop_flag(&self) -> Result<(), String> {
        if self.stop_flag.swap(false, Ordering::Relaxed) {
            return Err("stopped".to_string());
        }
        Ok(())
    }

    fn call_native(&mut self, native: Native, arguments: &[Value]) -> Result<Value, String> {
        match native {
            Native::CompileCode => self.compile_code(arguments),
            Native::RememberGlobals => {
                self.remember_globals();
                Ok(Value::Nothing)
            }
            Native::RestoreGlobals => self.restore_globals(arguments),
            _ => native.call_with(arguments),
        }
    }

    /// The globals that have a value and whose name starts with the prefix, without it.
    pub fn list_defined_globals(&self, prefix: &str) -> Vec<String> {
        self.global_names
            .iter()
            .zip(&self.globals)
            .filter(|(_, cell)| cell.borrow().is_some())
            .filter_map(|(name, _)| name.strip_prefix(prefix).map(str::to_string))
            .collect()
    }

    fn remember_globals(&mut self) {
        self.remembered_globals = self
            .globals
            .iter()
            .map(|cell| cell.borrow().clone())
            .collect();
    }

    /// Puts back the remembered value of each global whose name starts with the prefix, or is
    /// one of the other names: (restore-globals "math:" '(rule-table)). Newer globals become
    /// undefined.
    fn restore_globals(&mut self, arguments: &[Value]) -> Result<Value, String> {
        let [Value::Text(prefix), Value::List(other_names)] = arguments else {
            return Err("restore-globals: expects a prefix text and a list of names".to_string());
        };
        let prefix: String = prefix.iter().collect();
        let other_names: Vec<String> = other_names.iterate_items().map(|name| name.to_string()).collect();
        for (index, name) in self.global_names.iter().enumerate() {
            if !name.starts_with(&prefix) && !other_names.iter().any(|other| **other == **name) {
                continue;
            }
            let Some(cell) = self.globals.get(index) else {
                continue;
            };
            *cell.borrow_mut() = self.remembered_globals.get(index).cloned().flatten();
        }
        Ok(Value::Nothing)
    }

    /// Compiles an expression built by lisp code. Returns a function without parameters.
    fn compile_code(&mut self, arguments: &[Value]) -> Result<Value, String> {
        let expression: &[Value; 1] = expect_arguments(arguments)?;
        let prototype =
            compile_program(expression, &mut self.global_names).map_err(|error| match error {
                Error::Compile(message) => message,
                other => other.to_string(),
            })?;
        self.globals
            .resize_with(self.global_names.len(), Cell::default);
        Ok(Value::Function(Rc::new(Function {
            prototype: Rc::new(prototype),
            captures: Vec::new(),
        })))
    }

    fn find_cell<'a>(&'a self, frame: &'a Frame, variable: Variable) -> &'a Cell {
        match variable {
            Variable::Local(index) => &frame.locals[index],
            Variable::Capture(index) => &frame.function.captures[index],
            Variable::Global(index) => &self.globals[index],
        }
    }

    fn describe_missing_value(&self, frame: &Frame, variable: Variable) -> String {
        let prototype = &frame.function.prototype;
        let name = match variable {
            Variable::Local(index) => &prototype.local_names[index],
            Variable::Capture(index) => &prototype.capture_names[index],
            Variable::Global(index) => &self.global_names[index],
        };
        format!("{} is not defined", drop_namespace(name))
    }
}

fn pop_value(stack: &mut Vec<Value>) -> Value {
    stack.pop().expect("the compiler balances the stack")
}

fn build_frame(
    function: Rc<Function>,
    arguments: Vec<Value>,
    stack_start: usize,
) -> Result<Frame, String> {
    let prototype = &function.prototype;
    if arguments.len() != prototype.parameter_count {
        return Err(format!(
            "{} expects {} argument(s), got {}",
            prototype.name,
            prototype.parameter_count,
            arguments.len()
        ));
    }
    let mut locals: Vec<Cell> = arguments
        .into_iter()
        .map(|argument| Rc::new(Some(argument).into()))
        .collect();
    locals.resize_with(prototype.local_names.len(), Cell::default);
    Ok(Frame {
        function,
        locals,
        next_instruction: 0,
        stack_start,
    })
}
