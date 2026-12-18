//! Functions implemented in Rust. Their names are reserved, so `+` always means addition.

use std::cmp::Ordering;

use crate::automata::AutomataFunction;
use crate::list::List;
use crate::rational::Rational;
use crate::signal::SignalFunction;
use crate::value::Value;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Native {
    Add,
    Subtract,
    Multiply,
    Divide,
    Equal,
    Less,
    Greater,
    LessOrEqual,
    GreaterOrEqual,
    Not,
    List,
    First,
    Rest,
    Prepend,
    CountItems,
    IsNumber,
    /// True for a number made by approx: it prints as a decimal.
    IsApproximate,
    IsSymbol,
    IsText,
    IsList,
    GetCharacter,
    SliceText,
    JoinTexts,
    FormatValue,
    ParseNumber,
    MakeSymbol,
    GetNumerator,
    GetDenominator,
    Floor,
    /// The machine runs this one, because it needs the globals.
    CompileCode,
    /// The machine runs these two too: `clear` puts the globals back as the library left them.
    RememberGlobals,
    RestoreGlobals,
    Fail,
    Print,
    /// Exact integer functions, picked by a symbol: (discrete-math 'gcd 12 18).
    DiscreteMath,
    /// (approximate-formula formula digits): numeric parts become marked decimals.
    ApproximateFormula,
    /// FFT, filters and media loading, in signal/.
    Signal(SignalFunction),
    /// Cellular automata and the bit explorer, in automata/.
    Automata(AutomataFunction),
    /// (quantum-sample probabilities shots): measurement counts, in quantum.rs.
    QuantumSample,
}

const NAMES: [(&str, Native); 37] = [
    ("+", Native::Add),
    ("-", Native::Subtract),
    ("*", Native::Multiply),
    ("/", Native::Divide),
    ("=", Native::Equal),
    ("<", Native::Less),
    (">", Native::Greater),
    ("<=", Native::LessOrEqual),
    (">=", Native::GreaterOrEqual),
    ("not", Native::Not),
    ("list", Native::List),
    ("first", Native::First),
    ("rest", Native::Rest),
    ("prepend", Native::Prepend),
    ("count-items", Native::CountItems),
    ("is-number", Native::IsNumber),
    ("is-approximate", Native::IsApproximate),
    ("is-symbol", Native::IsSymbol),
    ("is-text", Native::IsText),
    ("is-list", Native::IsList),
    ("get-character", Native::GetCharacter),
    ("slice-text", Native::SliceText),
    ("join-texts", Native::JoinTexts),
    ("format-value", Native::FormatValue),
    ("parse-number", Native::ParseNumber),
    ("make-symbol", Native::MakeSymbol),
    ("get-numerator", Native::GetNumerator),
    ("get-denominator", Native::GetDenominator),
    ("floor", Native::Floor),
    ("compile-code", Native::CompileCode),
    ("remember-globals", Native::RememberGlobals),
    ("restore-globals", Native::RestoreGlobals),
    ("fail", Native::Fail),
    ("print", Native::Print),
    ("discrete-math", Native::DiscreteMath),
    ("approximate-formula", Native::ApproximateFormula),
    ("quantum-sample", Native::QuantumSample),
];

impl Native {
    pub fn find_by_name(name: &str) -> Option<Native> {
        NAMES
            .iter()
            .find(|(known, _)| *known == name)
            .map(|(_, native)| *native)
            .or_else(|| SignalFunction::find_by_name(name).map(Native::Signal))
            .or_else(|| AutomataFunction::find_by_name(name).map(Native::Automata))
    }

    pub fn get_name(self) -> &'static str {
        if let Native::Signal(function) = self {
            return function.get_name();
        }
        if let Native::Automata(function) = self {
            return function.get_name();
        }
        NAMES
            .iter()
            .find(|(_, known)| *known == self)
            .map_or("?", |(name, _)| name)
    }

    pub fn call_with(self, arguments: &[Value]) -> Result<Value, String> {
        self.compute_result(arguments)
            .map_err(|message| match self {
                Native::Fail | Native::DiscreteMath | Native::ApproximateFormula | Native::Automata(_)
                | Native::QuantumSample => message,
                // signal-load-image fails as load_image, the name programs use.
                Native::Signal(function) => {
                    let name = function.get_name().trim_start_matches("signal-").replace('-', "_");
                    format!("{name}: {message}")
                }
                _ => format!("{}: {message}", self.get_name()),
            })
    }

    fn compute_result(self, arguments: &[Value]) -> Result<Value, String> {
        match self {
            Native::Add => fold_numbers(&Rational::ZERO, arguments, |a, b| Ok(a.add_number(b))),
            Native::Multiply => {
                fold_numbers(&Rational::ONE, arguments, |a, b| Ok(a.multiply_number(b)))
            }
            Native::Subtract => match arguments {
                [] => Err("expects at least 1 argument".to_string()),
                [only] => Ok(Value::Number(expect_number(only)?.negate_number())),
                [first, others @ ..] => fold_numbers(expect_number(first)?, others, |a, b| {
                    Ok(a.subtract_number(b))
                }),
            },
            Native::Divide => match arguments {
                [] | [_] => Err("expects at least 2 arguments".to_string()),
                [first, others @ ..] => {
                    fold_numbers(expect_number(first)?, others, Rational::divide_number)
                }
            },
            Native::Equal => {
                let [left, right] = expect_arguments(arguments)?;
                Ok(Value::Boolean(left == right))
            }
            Native::Less => compare_values(arguments, Ordering::is_lt),
            Native::Greater => compare_values(arguments, Ordering::is_gt),
            Native::LessOrEqual => compare_values(arguments, Ordering::is_le),
            Native::GreaterOrEqual => compare_values(arguments, Ordering::is_ge),
            Native::Not => {
                let [value] = expect_arguments(arguments)?;
                Ok(Value::Boolean(!expect_boolean(value)?))
            }
            Native::List => Ok(Value::List(arguments.to_vec().into())),
            Native::First => {
                let [list] = expect_arguments(arguments)?;
                expect_list(list)?
                    .get_first()
                    .cloned()
                    .ok_or_else(|| "the list is empty".to_string())
            }
            Native::Rest => {
                let [list] = expect_arguments(arguments)?;
                let others = expect_list(list)?.get_rest().ok_or("the list is empty")?;
                Ok(Value::List(others.clone()))
            }
            Native::Prepend => {
                let [item, list] = expect_arguments(arguments)?;
                Ok(Value::List(expect_list(list)?.prepend_item(item.clone())))
            }
            Native::Print => {
                println!("{}", join_for_reading(arguments));
                Ok(Value::Nothing)
            }
            Native::Floor => {
                let [number] = expect_arguments(arguments)?;
                Ok(Value::Number(expect_number(number)?.round_down()))
            }
            Native::DiscreteMath => crate::discrete::call_discrete_function(arguments),
            Native::ApproximateFormula => {
                let [formula, digits] = expect_arguments(arguments)?;
                let digits = expect_number(digits)?
                    .to_small_integer()
                    .filter(|digits| (1..=100).contains(digits))
                    .ok_or("approx expects a number of digits from 1 to 100")?;
                crate::approx::approximate_formula(formula, digits as u32)
            }
            Native::Signal(function) => function.call_with(arguments),
            Native::Automata(function) => function.call_with(arguments),
            Native::QuantumSample => {
                let [probabilities, shots] = expect_arguments(arguments)?;
                crate::quantum::sample_measurements(probabilities, shots)
            }
            Native::CompileCode | Native::RememberGlobals | Native::RestoreGlobals => {
                Err("only the machine can run this".to_string())
            }
            Native::Fail => Err(join_for_reading(arguments)),
            Native::CountItems => {
                let [value] = expect_arguments(arguments)?;
                let count = match value {
                    Value::Text(characters) => characters.len(),
                    other => expect_list(other)?.count_items(),
                };
                Ok(Value::Number(Rational::from_count(count)))
            }
            Native::IsApproximate => check_type(arguments, |value| {
                matches!(value, Value::Number(number) if number.get_approximate_digits() > 0)
            }),
            Native::IsNumber => check_type(arguments, |value| matches!(value, Value::Number(_))),
            Native::IsSymbol => check_type(arguments, |value| matches!(value, Value::Symbol(_))),
            Native::IsText => check_type(arguments, |value| matches!(value, Value::Text(_))),
            Native::IsList => check_type(arguments, |value| matches!(value, Value::List(_))),
            Native::GetCharacter => {
                let [text, index] = expect_arguments(arguments)?;
                let (characters, index) = (expect_text(text)?, expect_index(index)?);
                let character = characters.get(index).ok_or("the index is past the end")?;
                Ok(Value::Text([*character].into()))
            }
            Native::SliceText => {
                let [text, start, end] = expect_arguments(arguments)?;
                let range = expect_index(start)?..expect_index(end)?;
                let slice = expect_text(text)?
                    .get(range)
                    .ok_or("the range is not in the text")?;
                Ok(Value::Text(slice.into()))
            }
            Native::JoinTexts => {
                let mut joined = Vec::new();
                for argument in arguments {
                    joined.extend_from_slice(expect_text(argument)?);
                }
                Ok(Value::Text(joined.into()))
            }
            Native::FormatValue => {
                let [value] = expect_arguments(arguments)?;
                Ok(Value::build_text(&value.format_for_reading()))
            }
            Native::ParseNumber => {
                let [text] = expect_arguments(arguments)?;
                let text: String = expect_text(text)?.iter().collect();
                Ok(Value::Number(Rational::parse_literal(&text)?))
            }
            Native::MakeSymbol => {
                let [text] = expect_arguments(arguments)?;
                let name: String = expect_text(text)?.iter().collect();
                Ok(Value::Symbol(name.into()))
            }
            Native::GetNumerator => {
                let [number] = expect_arguments(arguments)?;
                Ok(Value::Number(expect_number(number)?.get_numerator()))
            }
            Native::GetDenominator => {
                let [number] = expect_arguments(arguments)?;
                Ok(Value::Number(expect_number(number)?.get_denominator()))
            }
        }
    }
}

pub fn expect_boolean(value: &Value) -> Result<bool, String> {
    match value {
        Value::Boolean(boolean) => Ok(*boolean),
        other => Err(format!("expected true or false, got {other}")),
    }
}

fn expect_number(value: &Value) -> Result<&Rational, String> {
    match value {
        Value::Number(number) => Ok(number),
        other => Err(format!("expected a number, got {other}")),
    }
}

fn expect_text(value: &Value) -> Result<&[char], String> {
    match value {
        Value::Text(characters) => Ok(characters),
        other => Err(format!("expected a text, got {other}")),
    }
}

fn expect_index(value: &Value) -> Result<usize, String> {
    let index = expect_number(value)?.to_index();
    index.ok_or_else(|| format!("expected a position from 0, got {value}"))
}

fn check_type(arguments: &[Value], matches_type: fn(&Value) -> bool) -> Result<Value, String> {
    let [value] = expect_arguments(arguments)?;
    Ok(Value::Boolean(matches_type(value)))
}

fn join_for_reading(values: &[Value]) -> String {
    values
        .iter()
        .map(Value::format_for_reading)
        .collect::<Vec<_>>()
        .join(" ")
}

fn expect_list(value: &Value) -> Result<&List, String> {
    match value {
        Value::List(items) => Ok(items),
        other => Err(format!("expected a list, got {other}")),
    }
}

pub fn expect_arguments<const COUNT: usize>(
    arguments: &[Value],
) -> Result<&[Value; COUNT], String> {
    arguments
        .try_into()
        .map_err(|_| format!("expects {COUNT} argument(s), got {}", arguments.len()))
}

fn fold_numbers(
    start: &Rational,
    arguments: &[Value],
    combine_numbers: fn(&Rational, &Rational) -> Result<Rational, String>,
) -> Result<Value, String> {
    let mut total = start.clone();
    for argument in arguments {
        total = combine_numbers(&total, expect_number(argument)?)?;
    }
    Ok(Value::Number(total))
}

/// Compares two numbers, or two texts in alphabetical order.
fn compare_values(
    arguments: &[Value],
    accept_order: fn(Ordering) -> bool,
) -> Result<Value, String> {
    let order = match expect_arguments(arguments)? {
        [Value::Text(left), Value::Text(right)] => left.cmp(right),
        [left, right] => expect_number(left)?.compare_number(expect_number(right)?),
    };
    Ok(Value::Boolean(accept_order(order)))
}
