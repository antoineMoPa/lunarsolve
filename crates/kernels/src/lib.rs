//! Generic fast numerics for lunarsolve. Nothing here knows a domain: formulas as floats, FFT,
//! filters, big-integer number theory, precise decimals, random numbers, tables, image
//! and sound files.

pub mod activations;
pub mod approx;
pub mod discrete;
pub mod floats;
pub mod gamma_functions;
pub mod linear_system;
pub mod nonlinear_system;
pub mod numeric;
pub mod polynomial;
pub mod random;
pub mod signal;
pub mod system_options;
pub mod tables;

use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

/// Exact integer functions, picked by a symbol: (discrete-math 'gcd 12 18). And
/// (approximate-formula formula digits): numeric parts become marked decimals. And
/// (sort-numbers numbers): a plain list of exact numbers, from the smallest up.
pub static NATIVES: [NativeFunction; 3] = [
    NativeFunction { name: "discrete-math", call: discrete::call_discrete_function },
    NativeFunction { name: "approximate-formula", call: call_approximate_formula },
    NativeFunction { name: "sort-numbers", call: sort_numbers },
];

fn sort_numbers(arguments: &[Value]) -> Result<Value, String> {
    let [Value::List(items)] = arguments else {
        return Err("sort-numbers: expects a list".to_string());
    };
    let mut numbers = items
        .copy_to_vec()
        .into_iter()
        .map(|item| match item {
            Value::Number(number) => Ok(number),
            other => Err(format!("sort-numbers: expected numbers, got {other}")),
        })
        .collect::<Result<Vec<_>, _>>()?;
    numbers.sort_by(|left, right| left.compare_number(right));
    Ok(Value::List(numbers.into_iter().map(Value::Number).collect::<Vec<_>>().into()))
}

fn call_approximate_formula(arguments: &[Value]) -> Result<Value, String> {
    let [formula, Value::Number(digits)] = arguments else {
        return Err("approximate-formula: expects a formula and a number of digits".to_string());
    };
    let digits = digits
        .to_small_integer()
        .filter(|digits| (1..=100).contains(digits))
        .ok_or("approx expects a number of digits from 1 to 100")?;
    approx::approximate_formula(formula, digits as u32)
}

/// Every function of this crate, for `register_natives`.
pub fn list_natives() -> [&'static [NativeFunction]; 7] {
    [
        &NATIVES,
        &signal::NATIVES,
        &floats::NATIVES,
        &linear_system::NATIVES,
        &nonlinear_system::NATIVES,
        &polynomial::NATIVES,
        &tables::NATIVES,
    ]
}

/// The float functions formulas may call besides basic math (activations, gamma), for
/// `numeric::register_float_functions`.
pub fn register_float_functions() {
    numeric::register_float_functions(&activations::FLOAT_FUNCTIONS);
    numeric::register_float_functions(&floats::FLOAT_FUNCTIONS);
    numeric::register_float_functions(&gamma_functions::FLOAT_FUNCTIONS);
}
