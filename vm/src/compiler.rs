//! Turns values read from source into bytecode.
//!
//! Scoping: `define` at the top level makes a global. Inside a function, it makes a local that
//! belongs to the whole function. Inner functions share the variables they capture.

use std::rc::Rc;

use crate::bytecode::{drop_namespace, Instruction, Prototype, Variable};
use crate::error::Error;
use crate::native::Native;
use crate::value::Value;

const SPECIAL_FORMS: [&str; 12] = [
    "define",
    "set",
    "function",
    "return",
    "if",
    "while",
    "do",
    "and",
    "or",
    "quote",
    "load",
    "load-text",
];

/// The compiler recurses, so this limit protects the Rust stack from code built by lisp programs.
const MAXIMUM_NESTING: usize = 1000;

/// `global_names` persists between programs, so each REPL line sees the previous ones.
pub fn compile_program(
    expressions: &[Value],
    global_names: &mut Vec<Rc<str>>,
) -> Result<Prototype, Error> {
    check_nesting(expressions).map_err(Error::Compile)?;
    let mut compiler = Compiler {
        scopes: vec![Scope::default()],
        global_names,
    };
    let result = if expressions.is_empty() {
        compiler.emit_instruction(Instruction::Push(Value::Nothing));
        Ok(())
    } else {
        compiler.compile_sequence(expressions)
    };
    result.map_err(Error::Compile)?;
    Ok(compiler.finish_scope("program".into(), 0))
}

/// The function being compiled.
#[derive(Default)]
struct Scope {
    local_names: Vec<Rc<str>>,
    capture_names: Vec<Rc<str>>,
    capture_sources: Vec<Variable>,
    code: Vec<Instruction>,
}

struct Compiler<'a> {
    /// Innermost last. The first one is the top level.
    scopes: Vec<Scope>,
    global_names: &'a mut Vec<Rc<str>>,
}

impl Compiler<'_> {
    fn get_current_scope(&mut self) -> &mut Scope {
        self.scopes
            .last_mut()
            .expect("the top level scope stays until the end")
    }

    fn finish_scope(&mut self, name: Rc<str>, parameter_count: usize) -> Prototype {
        let scope = self.scopes.pop().expect("each scope is finished once");
        Prototype {
            name,
            parameter_count,
            local_names: scope.local_names,
            capture_names: scope.capture_names,
            capture_sources: scope.capture_sources,
            code: scope.code,
        }
    }

    fn emit_instruction(&mut self, instruction: Instruction) {
        self.get_current_scope().code.push(instruction);
    }

    /// Emits a jump whose target `point_jump_here` fills in later.
    fn emit_pending_jump(&mut self, build_jump: fn(usize) -> Instruction) -> usize {
        self.emit_instruction(build_jump(usize::MAX));
        self.get_current_scope().code.len() - 1
    }

    fn point_jump_here(&mut self, jump: usize) {
        let code = &mut self.get_current_scope().code;
        let here = code.len();
        match &mut code[jump] {
            Instruction::Jump(target) | Instruction::JumpIfFalse(target) => *target = here,
            other => unreachable!("{other:?} is not a jump"),
        }
    }

    fn compile_expression(&mut self, expression: &Value) -> Result<(), String> {
        match expression {
            Value::Symbol(name) => self.compile_name(name),
            Value::List(items) => match &items.copy_to_vec()[..] {
                [] => Err("() calls nothing; write '() for an empty list".to_string()),
                [Value::Symbol(name), arguments @ ..] if SPECIAL_FORMS.contains(&&**name) => {
                    self.compile_special_form(name, arguments)
                }
                [callee, arguments @ ..] => self.compile_call(callee, arguments),
            },
            constant => {
                self.emit_instruction(Instruction::Push(constant.clone()));
                Ok(())
            }
        }
    }

    fn compile_name(&mut self, name: &Rc<str>) -> Result<(), String> {
        if SPECIAL_FORMS.contains(&&**name) {
            return Err(format!("{name} is a keyword, not a value"));
        }
        let instruction = match Native::find_by_name(name) {
            Some(native) => Instruction::Push(Value::Native(native)),
            None => Instruction::Load(self.resolve_variable(name)),
        };
        self.emit_instruction(instruction);
        Ok(())
    }

    fn compile_call(&mut self, callee: &Value, arguments: &[Value]) -> Result<(), String> {
        let native = match callee {
            Value::Symbol(name) => Native::find_by_name(name),
            _ => None,
        };
        if native.is_none() {
            self.compile_expression(callee)?;
        }
        for argument in arguments {
            self.compile_expression(argument)?;
        }
        self.emit_instruction(match native {
            Some(native) => Instruction::CallNative(native, arguments.len()),
            None => Instruction::Call(arguments.len()),
        });
        Ok(())
    }

    fn compile_special_form(&mut self, form: &str, arguments: &[Value]) -> Result<(), String> {
        match (form, arguments) {
            ("quote", [quoted]) => {
                self.emit_instruction(Instruction::Push(quoted.clone()));
                Ok(())
            }
            ("define", [Value::Symbol(name), value]) => self.compile_define(name, value),
            ("set", [Value::Symbol(name), value]) => self.compile_set(name, value),
            ("function", [Value::List(parameters), body @ ..]) if !body.is_empty() => {
                self.compile_function("anonymous".into(), &parameters.copy_to_vec(), body)
            }
            ("return", [_]) if self.scopes.len() == 1 => {
                Err("return only works inside a function".to_string())
            }
            ("return", [value]) => {
                self.compile_expression(value)?;
                self.emit_instruction(Instruction::Return);
                Ok(())
            }
            ("if", [condition, then]) => self.compile_if(condition, then, &Value::Nothing),
            ("if", [condition, then, otherwise]) => self.compile_if(condition, then, otherwise),
            ("while", [condition, body @ ..]) if !body.is_empty() => {
                self.compile_while(condition, body)
            }
            ("do", body) if !body.is_empty() => self.compile_sequence(body),
            ("and", [last]) | ("or", [last]) => self.compile_expression(last),
            ("and", [first, others @ ..]) => self.compile_and(first, others),
            ("or", [first, others @ ..]) => self.compile_or(first, others),
            _ => Err(format!("expected {}", describe_form_usage(form))),
        }
    }

    fn compile_sequence(&mut self, expressions: &[Value]) -> Result<(), String> {
        for (index, expression) in expressions.iter().enumerate() {
            if index > 0 {
                self.emit_instruction(Instruction::Pop);
            }
            self.compile_expression(expression)?;
        }
        Ok(())
    }

    fn compile_define(&mut self, name: &Rc<str>, value: &Value) -> Result<(), String> {
        reject_reserved_name(name)?;
        self.compile_named_value(name, value)?;
        // At the top level no local exists, so this resolves to a global. Inside a function,
        // compile_function already declared the local.
        let variable = self.resolve_variable(name);
        self.emit_instruction(Instruction::Define(variable));
        self.emit_instruction(Instruction::Push(Value::Nothing));
        Ok(())
    }

    /// Compiles a value, and names it if it is a function, so errors can mention it.
    fn compile_named_value(&mut self, name: &Rc<str>, value: &Value) -> Result<(), String> {
        if let Value::List(items) = value {
            if let [Value::Symbol(form), Value::List(parameters), body @ ..] =
                &items.copy_to_vec()[..]
            {
                if &**form == "function" && !body.is_empty() {
                    return self.compile_function(
                        drop_namespace(name).into(),
                        &parameters.copy_to_vec(),
                        body,
                    );
                }
            }
        }
        self.compile_expression(value)
    }

    fn compile_set(&mut self, name: &Rc<str>, value: &Value) -> Result<(), String> {
        reject_reserved_name(name)?;
        self.compile_expression(value)?;
        let variable = self.resolve_variable(name);
        self.emit_instruction(Instruction::Set(variable));
        self.emit_instruction(Instruction::Push(Value::Nothing));
        Ok(())
    }

    fn compile_if(
        &mut self,
        condition: &Value,
        then: &Value,
        otherwise: &Value,
    ) -> Result<(), String> {
        self.compile_expression(condition)?;
        let jump_to_otherwise = self.emit_pending_jump(Instruction::JumpIfFalse);
        self.compile_expression(then)?;
        let jump_to_end = self.emit_pending_jump(Instruction::Jump);
        self.point_jump_here(jump_to_otherwise);
        self.compile_expression(otherwise)?;
        self.point_jump_here(jump_to_end);
        Ok(())
    }

    fn compile_and(&mut self, first: &Value, others: &[Value]) -> Result<(), String> {
        self.compile_expression(first)?;
        let jump_to_false = self.emit_pending_jump(Instruction::JumpIfFalse);
        self.compile_special_form("and", others)?;
        let jump_to_end = self.emit_pending_jump(Instruction::Jump);
        self.point_jump_here(jump_to_false);
        self.emit_instruction(Instruction::Push(Value::Boolean(false)));
        self.point_jump_here(jump_to_end);
        Ok(())
    }

    fn compile_or(&mut self, first: &Value, others: &[Value]) -> Result<(), String> {
        self.compile_expression(first)?;
        let jump_to_others = self.emit_pending_jump(Instruction::JumpIfFalse);
        self.emit_instruction(Instruction::Push(Value::Boolean(true)));
        let jump_to_end = self.emit_pending_jump(Instruction::Jump);
        self.point_jump_here(jump_to_others);
        self.compile_special_form("or", others)?;
        self.point_jump_here(jump_to_end);
        Ok(())
    }

    fn compile_while(&mut self, condition: &Value, body: &[Value]) -> Result<(), String> {
        let start = self.get_current_scope().code.len();
        self.compile_expression(condition)?;
        let jump_to_end = self.emit_pending_jump(Instruction::JumpIfFalse);
        self.compile_sequence(body)?;
        self.emit_instruction(Instruction::Pop);
        self.emit_instruction(Instruction::Jump(start));
        self.point_jump_here(jump_to_end);
        self.emit_instruction(Instruction::Push(Value::Nothing));
        Ok(())
    }

    fn compile_function(
        &mut self,
        name: Rc<str>,
        parameters: &[Value],
        body: &[Value],
    ) -> Result<(), String> {
        let mut scope = Scope::default();
        for parameter in parameters {
            let Value::Symbol(parameter) = parameter else {
                return Err(format!("{name}: {parameter} is not a parameter name"));
            };
            reject_reserved_name(parameter)?;
            if scope.local_names.contains(parameter) {
                return Err(format!("{name}: parameter {parameter} appears twice"));
            }
            scope.local_names.push(parameter.clone());
        }
        for expression in body {
            collect_defined_names(expression, &mut scope.local_names);
        }
        self.scopes.push(scope);
        self.compile_sequence(body)?;
        let prototype = self.finish_scope(name, parameters.len());
        self.emit_instruction(Instruction::MakeFunction(Rc::new(prototype)));
        Ok(())
    }

    fn resolve_variable(&mut self, name: &Rc<str>) -> Variable {
        let innermost = self.scopes.len() - 1;
        if let Some(variable) = self.resolve_in_scope(innermost, name) {
            return variable;
        }
        let known = self.global_names.iter().position(|global| global == name);
        Variable::Global(known.unwrap_or_else(|| {
            self.global_names.push(name.clone());
            self.global_names.len() - 1
        }))
    }

    /// Finds a local of this scope or of an enclosing one. Each scope in between captures it.
    fn resolve_in_scope(&mut self, depth: usize, name: &Rc<str>) -> Option<Variable> {
        let scope = &self.scopes[depth];
        if let Some(index) = scope.local_names.iter().position(|local| local == name) {
            return Some(Variable::Local(index));
        }
        if let Some(index) = scope
            .capture_names
            .iter()
            .position(|capture| capture == name)
        {
            return Some(Variable::Capture(index));
        }
        let source = self.resolve_in_scope(depth.checked_sub(1)?, name)?;
        let scope = &mut self.scopes[depth];
        scope.capture_names.push(name.clone());
        scope.capture_sources.push(source);
        Some(Variable::Capture(scope.capture_names.len() - 1))
    }
}

fn check_nesting(expressions: &[Value]) -> Result<(), String> {
    let mut pending: Vec<(&Value, usize)> = expressions.iter().map(|value| (value, 0)).collect();
    while let Some((value, depth)) = pending.pop() {
        if depth > MAXIMUM_NESTING {
            return Err(format!("more than {MAXIMUM_NESTING} nested expressions"));
        }
        if let Value::List(items) = value {
            pending.extend(items.iterate_items().map(|item| (item, depth + 1)));
        }
    }
    Ok(())
}

/// Collects the names a function body defines, without entering inner functions or quoted data.
fn collect_defined_names(expression: &Value, names: &mut Vec<Rc<str>>) {
    let Value::List(items) = expression else {
        return;
    };
    if let Some(Value::Symbol(form)) = items.get_first() {
        if matches!(&**form, "function" | "quote") {
            return;
        }
        if let ("define", Some(Value::Symbol(name))) = (&**form, items.iterate_items().nth(1)) {
            if !names.contains(name) {
                names.push(name.clone());
            }
        }
    }
    for item in items.iterate_items() {
        collect_defined_names(item, names);
    }
}

fn reject_reserved_name(name: &str) -> Result<(), String> {
    if SPECIAL_FORMS.contains(&name) || Native::find_by_name(name).is_some() {
        return Err(format!("{name} is reserved"));
    }
    Ok(())
}

fn describe_form_usage(form: &str) -> &'static str {
    match form {
        "define" => "(define name value)",
        "set" => "(set name value)",
        "function" => "(function (parameters...) body...)",
        "return" => "(return value)",
        "if" => "(if condition then else)",
        "while" => "(while condition body...)",
        "do" => "(do expressions...)",
        "and" => "(and conditions...)",
        "or" => "(or conditions...)",
        // The loader already replaced the valid ones.
        "load" => "(load \"file.lisp\") at the top level",
        "load-text" => "(load-text name \"file\") at the top level",
        _ => "(quote expression)",
    }
}
