//! `bitplot(formula)`: a condition on the integers i, j (the pixel) and t (the time), drawn by
//! the graphics card. This turns the formula into a GLSL ES 3.0 expression that the page puts
//! in its shader.
//!
//! The condition is a bool. An integer formula counts as true when it is not 0. Division and
//! `mod` by 0 give 0 instead of crashing the shader, and both round down, like in lunarsolve.

use serde_json::{json, Value as Json};

use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

/// GLSL functions that the expression calls. The page puts them before its main function.
pub const BITPLOT_GLSL_HELPERS: &str = "\
int divide_whole(int a, int b) {
  if (b == 0) return 0;
  int q = a / b;
  if (a % b != 0 && ((a < 0) != (b < 0))) q -= 1;
  return q;
}
int modulo_whole(int a, int b) {
  if (b == 0) return 0;
  int r = a % b;
  if (r != 0 && ((r < 0) != (b < 0))) r += b;
  return r;
}";

const MAXIMUM_POWER: i64 = 8;

#[derive(Debug, Clone, Copy, PartialEq)]
enum Kind {
    Integer,
    Condition,
}

struct Translated {
    glsl: String,
    text: String,
    kind: Kind,
    /// Looser operators have a lower number, to put parentheses in the text only when needed.
    precedence: u8,
}

const ATOM: u8 = 10;

/// The tree of the formula as the parser builds it, and the view: a list of 0 or 3 numbers, the
/// pixel in the bottom left corner and how many pixels the picture is high (0, 0, 256 if none).
/// Returns (bitplot text glsl i j size).
pub fn compile_bitplot(tree: &Value, view: &Value) -> Result<Value, String> {
    let compiled = compile_bitplot_formula(tree)?;
    let mut items = vec![
        Value::Symbol("bitplot".into()),
        Value::build_text(&compiled.0),
        Value::build_text(&compiled.1),
    ];
    items.extend(read_view(view)?);
    Ok(Value::List(items.into()))
}

fn read_view(view: &Value) -> Result<Vec<Value>, String> {
    let Value::List(items) = view else {
        return Err(format!("unknown view {view}"));
    };
    let numbers = items.copy_to_vec();
    match &numbers[..] {
        [] => Ok([0, 0, 256].map(|number| Value::Number(Rational::from_count(number))).to_vec()),
        [Value::Number(_), Value::Number(_), Value::Number(size)] if size.to_float() > 0.0 => Ok(numbers),
        [Value::Number(_), Value::Number(_), Value::Number(_)] => {
            Err("the size of a bitplot must be above 0".to_string())
        }
        _ => Err("write bitplot(formula, i, j, size), with numbers".to_string()),
    }
}

/// Returns the formula as text, and as a GLSL condition.
pub fn compile_bitplot_formula(tree: &Value) -> Result<(String, String), String> {
    let translated = translate_tree(tree)?;
    let glsl = match translated.kind {
        Kind::Condition => translated.glsl,
        Kind::Integer => format!("({} != 0)", translated.glsl),
    };
    Ok((translated.text, glsl))
}

fn describe_wrong_kind(wanted: &str, found: &Translated) -> String {
    format!("bitplot expected {wanted}, got {}", found.text)
}

fn expect_integer(translated: Translated) -> Result<Translated, String> {
    if translated.kind != Kind::Integer {
        return Err(describe_wrong_kind("a number", &translated));
    }
    Ok(translated)
}

fn expect_condition(translated: Translated) -> Result<Translated, String> {
    if translated.kind != Kind::Condition {
        return Err(describe_wrong_kind("a condition like i < j", &translated));
    }
    Ok(translated)
}

/// Adds parentheses around the text of an operand that binds looser than its operator.
fn wrap_text(operand: &Translated, precedence: u8) -> String {
    if operand.precedence < precedence {
        format!("({})", operand.text)
    } else {
        operand.text.clone()
    }
}

fn build_binary(operator: &str, glsl_operator: &str, precedence: u8, kind: Kind, left: Translated, right: Translated) -> Translated {
    Translated {
        glsl: format!("({} {glsl_operator} {})", left.glsl, right.glsl),
        text: format!("{} {operator} {}", wrap_text(&left, precedence), wrap_text(&right, precedence + 1)),
        kind,
        precedence,
    }
}

fn build_call(name: &str, glsl_function: &str, arguments: Vec<Translated>) -> Translated {
    let texts: Vec<&str> = arguments.iter().map(|argument| argument.text.as_str()).collect();
    let glsls: Vec<&str> = arguments.iter().map(|argument| argument.glsl.as_str()).collect();
    Translated {
        glsl: format!("{glsl_function}({})", glsls.join(", ")),
        text: format!("{name}({})", texts.join(", ")),
        kind: Kind::Integer,
        precedence: ATOM,
    }
}

fn translate_tree(tree: &Value) -> Result<Translated, String> {
    match tree {
        Value::Number(number) => {
            let integer = number
                .to_small_integer()
                .ok_or_else(|| format!("bitplot works with whole numbers, got {number}. Use // for whole-number division"))?;
            Ok(Translated {
                glsl: if integer < 0 { format!("({integer})") } else { integer.to_string() },
                text: integer.to_string(),
                kind: Kind::Integer,
                precedence: if integer < 0 { 5 } else { ATOM },
            })
        }
        Value::Boolean(value) => Ok(Translated {
            glsl: value.to_string(),
            text: value.to_string(),
            kind: Kind::Condition,
            precedence: ATOM,
        }),
        Value::Symbol(name) if matches!(&**name, "i" | "j" | "t") => Ok(Translated {
            glsl: name.to_string(),
            text: name.to_string(),
            kind: Kind::Integer,
            precedence: ATOM,
        }),
        Value::Symbol(name) => Err(format!("bitplot only knows i, j and t, not {name}")),
        Value::List(items) => {
            let items = items.copy_to_vec();
            let Some((Value::Symbol(operator), operands)) = items.split_first() else {
                return Err(format!("bitplot cannot read {tree}"));
            };
            translate_operation(operator, operands)
        }
        other => Err(format!("bitplot cannot read {other}")),
    }
}

fn translate_all(operands: &[Value]) -> Result<Vec<Translated>, String> {
    operands.iter().map(translate_tree).collect()
}

fn translate_operation(operator: &str, operands: &[Value]) -> Result<Translated, String> {
    if operator == "call" {
        return translate_call(operands);
    }
    if operator == "^" {
        return translate_power(operands);
    }
    let mut translated = translate_all(operands)?;
    match (operator, translated.len()) {
        ("-", 1) => {
            let only = expect_integer(translated.remove(0))?;
            Ok(Translated {
                glsl: format!("(-{})", only.glsl),
                text: format!("-{}", wrap_text(&only, 6)),
                kind: Kind::Integer,
                precedence: 6,
            })
        }
        ("not", 1) => {
            let only = expect_condition(translated.remove(0))?;
            Ok(Translated {
                glsl: format!("(!{})", only.glsl),
                text: format!("not {}", wrap_text(&only, 2)),
                kind: Kind::Condition,
                precedence: 2,
            })
        }
        (_, 2) => {
            let right = translated.remove(1);
            let left = translated.remove(0);
            translate_binary(operator, left, right)
        }
        ("/", _) => Err("bitplot has whole numbers only: write a // b".to_string()),
        _ => Err(format!("bitplot cannot read the operator {operator}")),
    }
}

fn translate_binary(operator: &str, left: Translated, right: Translated) -> Result<Translated, String> {
    match operator {
        "+" | "-" => Ok(build_binary(operator, operator, 4, Kind::Integer, expect_integer(left)?, expect_integer(right)?)),
        "*" => Ok(build_binary("*", "*", 5, Kind::Integer, expect_integer(left)?, expect_integer(right)?)),
        "//" => {
            let (left, right) = (expect_integer(left)?, expect_integer(right)?);
            let glsl = format!("divide_whole({}, {})", left.glsl, right.glsl);
            let mut built = build_binary("//", "//", 5, Kind::Integer, left, right);
            built.glsl = glsl;
            Ok(built)
        }
        "/" => Err("bitplot has whole numbers only: write a // b".to_string()),
        "==" | "!=" | "<" | "<=" | ">" | ">=" => {
            Ok(build_binary(operator, operator, 3, Kind::Condition, expect_integer(left)?, expect_integer(right)?))
        }
        "and" => Ok(build_binary("and", "&&", 1, Kind::Condition, expect_condition(left)?, expect_condition(right)?)),
        "or" => Ok(build_binary("or", "||", 0, Kind::Condition, expect_condition(left)?, expect_condition(right)?)),
        other => Err(format!("bitplot cannot read the operator {other}")),
    }
}

/// a^2 with a small whole exponent is a product. For bits, write xor(a, b).
fn translate_power(operands: &[Value]) -> Result<Translated, String> {
    let [base, Value::Number(exponent)] = operands else {
        return Err("bitplot reads ^ only with a whole exponent, like i^2. For bits, write xor(a, b)".to_string());
    };
    let exponent = exponent
        .to_small_integer()
        .filter(|power| (1..=MAXIMUM_POWER as i32).contains(power))
        .ok_or_else(|| format!("bitplot reads powers from 1 to {MAXIMUM_POWER}. For bits, write xor(a, b)"))?;
    let base = expect_integer(translate_tree(base)?)?;
    let product = vec![base.glsl.as_str(); exponent as usize].join(" * ");
    Ok(Translated {
        glsl: format!("({product})"),
        text: format!("{}^{exponent}", wrap_text(&base, ATOM)),
        kind: Kind::Integer,
        precedence: 7,
    })
}

fn translate_call(operands: &[Value]) -> Result<Translated, String> {
    let Some((Value::Symbol(name), arguments)) = operands.split_first() else {
        return Err("bitplot cannot read this call".to_string());
    };
    let translated: Vec<Translated> = translate_all(arguments)?
        .into_iter()
        .map(expect_integer)
        .collect::<Result<_, _>>()?;
    let infix = |symbol: &str| {
        let [left, right] = &translated[..] else { unreachable!() };
        Translated {
            glsl: format!("({} {symbol} {})", left.glsl, right.glsl),
            text: format!("{name}({}, {})", left.text, right.text),
            kind: Kind::Integer,
            precedence: ATOM,
        }
    };
    match (&**name, translated.len()) {
        ("xor", 2) => Ok(infix("^")),
        ("bitand", 2) => Ok(infix("&")),
        ("bitor", 2) => Ok(infix("|")),
        ("mod", 2) => Ok(build_call("mod", "modulo_whole", translated)),
        ("quotient", 2) => Ok(build_call("quotient", "divide_whole", translated)),
        ("abs", 1) => Ok(build_call("abs", "abs", translated)),
        ("min", 2) => Ok(build_call("min", "min", translated)),
        ("max", 2) => Ok(build_call("max", "max", translated)),
        (known @ ("xor" | "bitand" | "bitor" | "mod" | "quotient" | "abs" | "min" | "max"), count) => {
            Err(format!("{known} has the wrong number of arguments ({count})"))
        }
        (other, _) => Err(format!(
            "bitplot knows xor, bitand, bitor, mod, quotient, abs, min and max, not {other}"
        )),
    }
}

/// (bitplot text glsl), as the page reads it.
pub fn describe_bitplot_as_json(value: &Value) -> Result<Json, String> {
    let Value::List(items) = value else {
        return Err(format!("unknown output {value}"));
    };
    match &items.copy_to_vec()[..] {
        [Value::Symbol(kind), Value::Text(text), Value::Text(glsl), Value::Number(i), Value::Number(j), Value::Number(size)]
            if &**kind == "bitplot" =>
        {
            Ok(json!({
                "kind": "bitplot",
                "text": text.iter().collect::<String>(),
                "glsl": glsl.iter().collect::<String>(),
                "shaderHelpers": BITPLOT_GLSL_HELPERS,
                "view": [i.to_float(), j.to_float(), size.to_float()],
            }))
        }
        _ => Err(format!("unknown output {value}")),
    }
}
