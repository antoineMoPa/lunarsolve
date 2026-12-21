//! Generic fast numerics for lunarsolve. Nothing here knows a domain: formulas as floats, FFT,
//! filters, big-integer number theory, precise decimals, random numbers, image and sound files.

pub mod activations;
pub mod approx;
pub mod discrete;
pub mod floats;
pub mod linear_system;
pub mod nonlinear_system;
pub mod numeric;
pub mod polynomial;
pub mod random;
pub mod signal;
pub mod system_options;

use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

/// Exact integer functions, picked by a symbol: (discrete-math 'gcd 12 18). And
/// (approximate-formula formula digits): numeric parts become marked decimals.
pub static NATIVES: [NativeFunction; 2] = [
    NativeFunction { name: "discrete-math", call: discrete::call_discrete_function },
    NativeFunction { name: "approximate-formula", call: call_approximate_formula },
];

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
pub fn list_natives() -> [&'static [NativeFunction]; 6] {
    [
        &NATIVES,
        &signal::NATIVES,
        &floats::NATIVES,
        &linear_system::NATIVES,
        &nonlinear_system::NATIVES,
        &polynomial::NATIVES,
    ]
}

/// The float functions formulas may call besides basic math (activations), for
/// `numeric::register_float_functions`.
pub fn register_float_functions() {
    numeric::register_float_functions(&activations::FLOAT_FUNCTIONS);
    numeric::register_float_functions(&floats::FLOAT_FUNCTIONS);
}
