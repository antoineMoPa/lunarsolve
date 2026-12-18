//! Turns a formula of complex numbers into a GLSL expression, for the plots that the graphics
//! card draws. A complex number is a vec2. The helper functions are in glsl_helpers.glsl.

use std::rc::Rc;

use lunarsolve_vm::value::Value;

/// The helper functions that every expression may use, written in GLSL.
pub const GLSL_HELPERS: &str = include_str!("glsl_helpers.glsl");

const MAXIMUM_EXPRESSION_LENGTH: usize = 20_000;
const MAXIMUM_INTEGER_POWER: i32 = 256;

/// Writes the formula as a vec2 expression. The names become the variables v0, v1...
pub fn compile_glsl_expression(formula: &Value, names: &[Rc<str>]) -> Result<String, String> {
    let expression = write_expression(formula, names)?;
    if expression.len() > MAXIMUM_EXPRESSION_LENGTH {
        return Err(format!("{formula} is too long to draw"));
    }
    Ok(expression)
}

fn write_constant(number: f64, formula: &Value) -> Result<String, String> {
    if !number.is_finite() || number.abs() > 1e30 {
        return Err(format!("cannot draw {formula}: the number is too large"));
    }
    Ok(format!("vec2({number:?}, 0.0)"))
}

fn write_expression(formula: &Value, names: &[Rc<str>]) -> Result<String, String> {
    match formula {
        Value::Number(number) => write_constant(number.to_float(), formula),
        Value::Symbol(name) if &**name == "π" => write_constant(std::f64::consts::PI, formula),
        Value::Symbol(name) if &**name == "ⅈ" => Ok("vec2(0.0, 1.0)".to_string()),
        Value::Symbol(name) if &**name == "t" && !names.iter().any(|known| &**known == "t") => {
            Ok("vec2(uTime, 0.0)".to_string())
        }
        Value::Symbol(name) => match names.iter().position(|known| known == name) {
            Some(index) => Ok(format!("v{index}")),
            None => Err(format!("cannot draw {name}: it has no value here")),
        },
        Value::List(items) => {
            let items = items.copy_to_vec();
            let [Value::Symbol(operation), operands @ ..] = &items[..] else {
                return Err(format!("cannot draw {formula}"));
            };
            write_operation(operation, operands, formula, names)
        }
        _ => Err(format!("cannot draw {formula}")),
    }
}

fn write_operation(
    operation: &str,
    operands: &[Value],
    formula: &Value,
    names: &[Rc<str>],
) -> Result<String, String> {
    if let ("^", [base, Value::Number(exponent)]) = (operation, operands) {
        let base = write_expression(base, names)?;
        if let Some(exponent) = exponent.to_small_integer() {
            if exponent.abs() <= MAXIMUM_INTEGER_POWER {
                return Ok(match exponent {
                    0 => "vec2(1.0, 0.0)".to_string(),
                    1 => base,
                    2 => format!("csquare({base})"),
                    _ => format!("cpower_integer({base}, {exponent})"),
                });
            }
        }
        if exponent.to_float() == 0.5 {
            return Ok(format!("csqrt({base})"));
        }
    }
    let written: Vec<String> = operands
        .iter()
        .map(|operand| write_expression(operand, names))
        .collect::<Result<_, _>>()?;
    let join_with = |function: &str| {
        written
            .iter()
            .cloned()
            .reduce(|left, right| format!("{function}({left}, {right})"))
    };
    let unary = |function: &str| match &written[..] {
        [argument] => Ok(format!("{function}({argument})")),
        _ => Err(format!("cannot draw {formula}")),
    };
    match operation {
        "+" => Ok(format!("({})", written.join(" + "))),
        "*" => join_with("cmultiply").ok_or_else(|| format!("cannot draw {formula}")),
        "^" if written.len() == 2 => Ok(format!("cpower({}, {})", written[0], written[1])),
        "sin" => unary("csine"),
        "cos" => unary("ccosine"),
        "exp" => unary("cexponential"),
        "ln" => unary("clogarithm"),
        "abs" => unary("cabsolute"),
        "atan" => unary("carctangent"),
        other => Err(format!(
            "cannot draw {other}: the graphics card only knows + * ^ sin cos exp ln abs atan"
        )),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use lunarsolve_vm::reader::read_program;

    fn compile(source: &str) -> Result<String, String> {
        let formula = read_program(source).unwrap().remove(0);
        compile_glsl_expression(&formula, &["z".into(), "c".into()])
    }

    #[test]
    fn writes_arithmetic() {
        assert_eq!(
            compile("(+ (^ z 2) c)").unwrap(),
            "(csquare(v0) + v1)"
        );
        assert_eq!(
            compile("(* 1/2 z c)").unwrap(),
            "cmultiply(cmultiply(vec2(0.5, 0.0), v0), v1)"
        );
        assert_eq!(compile("ⅈ").unwrap(), "vec2(0.0, 1.0)");
    }

    #[test]
    fn writes_time_as_a_uniform() {
        assert_eq!(
            compile("(+ z (exp (* ⅈ t)))").unwrap(),
            "(v0 + cexponential(cmultiply(vec2(0.0, 1.0), vec2(uTime, 0.0))))"
        );
    }

    #[test]
    fn writes_powers() {
        assert_eq!(compile("(^ z 3)").unwrap(), "cpower_integer(v0, 3)");
        assert_eq!(compile("(^ z -1)").unwrap(), "cpower_integer(v0, -1)");
        assert_eq!(compile("(^ z 1/2)").unwrap(), "csqrt(v0)");
        assert_eq!(compile("(^ z 1/3)").unwrap(), "cpower(v0, vec2(0.3333333333333333, 0.0))");
        assert_eq!(compile("(^ z 0)").unwrap(), "vec2(1.0, 0.0)");
    }

    #[test]
    fn writes_functions() {
        assert_eq!(compile("(exp (* ⅈ z))").unwrap(), "cexponential(cmultiply(vec2(0.0, 1.0), v0))");
        assert_eq!(compile("(sin z)").unwrap(), "csine(v0)");
        assert_eq!(compile("(abs z)").unwrap(), "cabsolute(v0)");
    }

    #[test]
    fn refuses_what_it_cannot_draw() {
        assert_eq!(compile("(+ z w)").unwrap_err(), "cannot draw w: it has no value here");
        assert_eq!(
            compile("(g z)").unwrap_err(),
            "cannot draw g: the graphics card only knows + * ^ sin cos exp ln abs atan"
        );
        assert!(compile("(^ z 1000000)").is_ok());
        assert!(compile("(* 100000000000000000000000000000000000 z)").is_err());
    }
}
