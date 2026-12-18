//! Exact integer math of any size: gcd, primes, factors, modular arithmetic.
//!
//! The lisp side (lib/discrete.lisp) checks the arguments, so these errors are a second line.

use num_bigint::BigInt;
use num_integer::Integer;
use num_traits::{One, Signed, ToPrimitive, Zero};

use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

const MAX_PRIMES_LIMIT: u64 = 10_000_000;
const MAX_FACTORIAL: u64 = 20_000;
const MAX_FIBONACCI: u64 = 1_000_000;
const MAX_BINOMIAL_STEPS: u64 = 100_000;
const MAX_DIVISORS: usize = 1_000_000;

/// The first 24 primes. The first 13 prove primality below 3.3e24, all 24 make a miss
/// astronomically unlikely above that.
const WITNESSES: [u64; 24] = [
    2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89,
];

/// Arguments: the function's name as a symbol, then its integers.
pub fn call_discrete_function(arguments: &[Value]) -> Result<Value, String> {
    let Some((Value::Symbol(name), values)) = arguments.split_first() else {
        return Err("expects a function name first".to_string());
    };
    if let Some(value) = convert_text_function(name, values)? {
        return Ok(value);
    }
    let integers = values
        .iter()
        .map(|value| match value {
            Value::Number(number) => number
                .to_big_integer()
                .ok_or_else(|| format!("{name} expects integers, got {number}")),
            other => Err(format!("{name} expects integers, got {other}")),
        })
        .collect::<Result<Vec<BigInt>, String>>()?;
    compute_discrete_function(name, &integers)
}

fn compute_discrete_function(name: &str, integers: &[BigInt]) -> Result<Value, String> {
    match (name, integers) {
        ("gcd", _) => Ok(number(integers.iter().fold(BigInt::zero(), |a, b| a.gcd(b)))),
        ("lcm", _) => Ok(number(integers.iter().fold(BigInt::one(), |a, b| a.lcm(b)))),
        ("mod", [a, n]) => {
            check_not_zero(n, "mod")?;
            Ok(number(a.mod_floor(n)))
        }
        ("quotient", [a, n]) => {
            check_not_zero(n, "quotient")?;
            Ok(number(a.div_floor(n)))
        }
        ("xor", [a, b]) => Ok(number(a ^ b)),
        ("bitand", [a, b]) => Ok(number(a & b)),
        ("bitor", [a, b]) => Ok(number(a | b)),
        ("is_prime", [n]) => Ok(Value::Boolean(check_is_prime(n))),
        ("next_prime", [n]) => Ok(number(find_next_prime(n))),
        ("primes", [n]) => list_primes_up_to(n),
        ("factor", [n]) => {
            let pairs = factor_integer(n)?;
            Ok(math_list(pairs.into_iter().map(|(prime, count)| {
                math_list([number(prime), number(count.into())])
            })))
        }
        ("divisors", [n]) => list_divisors(n),
        ("factorial", [n]) => compute_factorial(n),
        ("binomial", [n, k]) => compute_binomial(n, k),
        ("fibonacci", [n]) => compute_fibonacci(n),
        ("totient", [n]) => compute_totient(n),
        ("power_mod", [a, b, n]) => compute_power_mod(a, b, n),
        ("inverse_mod", [a, n]) => compute_inverse_mod(a, n),
        ("bezout", [a, b]) => {
            let (g, u, v) = extend_gcd(a, b);
            Ok(math_list([number(g), number(u), number(v)]))
        }
        _ => Err(format!("{name} does not take {} argument(s)", integers.len())),
    }
}

/// text_to_number, number_to_text, and power_mod on a text: a text is the big-endian number
/// of its UTF-8 bytes, so "A" is 65 and "AB" is 65*256 + 66.
fn convert_text_function(name: &str, values: &[Value]) -> Result<Option<Value>, String> {
    match (name, values) {
        ("text_to_number", [Value::Text(characters)]) => {
            Ok(Some(number(convert_text_to_number(characters))))
        }
        ("text_to_number", [other]) => Err(format!("text_to_number expects a text, got {other}")),
        ("number_to_text", [Value::Number(value)]) => {
            let integer = value
                .to_big_integer()
                .ok_or_else(|| format!("number_to_text expects an integer, got {value}"))?;
            convert_number_to_text(&integer).map(Some)
        }
        ("power_mod", [Value::Text(characters), exponent, modulus]) => {
            let message = convert_text_to_number(characters);
            let too_long = matches!(modulus, Value::Number(n) if n.to_big_integer().is_some_and(|n| message >= n));
            if too_long {
                return Err(
                    "power_mod: the text is too long for this modulus, pick bigger primes".into(),
                );
            }
            let arguments = [
                Value::Symbol("power_mod".into()),
                number(message),
                exponent.clone(),
                modulus.clone(),
            ];
            call_discrete_function(&arguments).map(Some)
        }
        _ => Ok(None),
    }
}

fn convert_text_to_number(characters: &[char]) -> BigInt {
    let text: String = characters.iter().collect();
    BigInt::from_bytes_be(num_bigint::Sign::Plus, text.as_bytes())
}

fn convert_number_to_text(integer: &BigInt) -> Result<Value, String> {
    if integer.is_negative() {
        return Err("number_to_text expects a number from 0".to_string());
    }
    let (_, bytes) = integer.to_bytes_be();
    let bytes = if integer.is_zero() { Vec::new() } else { bytes };
    String::from_utf8(bytes)
        .map(|text| Value::build_text(&text))
        .map_err(|_| format!("number_to_text: {integer} is not the number of a text"))
}

fn number(integer: BigInt) -> Value {
    Value::Number(Rational::from_big_integer(integer))
}

/// A math list is ([] item...).
fn math_list(items: impl IntoIterator<Item = Value>) -> Value {
    let mut all = vec![Value::Symbol("[]".into())];
    all.extend(items);
    Value::List(all.into())
}

fn check_not_zero(n: &BigInt, name: &str) -> Result<(), String> {
    if n.is_zero() {
        return Err(format!("{name} cannot divide by 0"));
    }
    Ok(())
}

fn check_positive(n: &BigInt, name: &str) -> Result<(), String> {
    if !n.is_positive() {
        return Err(format!("{name} expects a positive integer, got {n}"));
    }
    Ok(())
}

/// Reads an integer from 0 up to a limit.
fn read_limited(n: &BigInt, limit: u64, name: &str) -> Result<u64, String> {
    if n.is_negative() {
        return Err(format!("{name} expects an integer from 0, got {n}"));
    }
    n.to_u64()
        .filter(|small| *small <= limit)
        .ok_or_else(|| format!("{name} supports up to {limit}, got {n}"))
}

// ---- Primes ----

fn check_is_prime(n: &BigInt) -> bool {
    if *n < BigInt::from(2) {
        return false;
    }
    for witness in WITNESSES {
        let witness = BigInt::from(witness);
        if *n == witness {
            return true;
        }
        if (n % &witness).is_zero() {
            return false;
        }
    }
    let one = BigInt::one();
    let n_minus_one = n - &one;
    let twos = n_minus_one.trailing_zeros().unwrap_or(0);
    let odd_part = &n_minus_one >> twos;
    let witnesses = if n.bits() <= 81 { &WITNESSES[..13] } else { &WITNESSES[..] };
    'witness: for witness in witnesses {
        let mut x = BigInt::from(*witness).modpow(&odd_part, n);
        if x == one || x == n_minus_one {
            continue;
        }
        for _ in 1..twos {
            x = (&x * &x).mod_floor(n);
            if x == n_minus_one {
                continue 'witness;
            }
        }
        return false;
    }
    true
}

fn find_next_prime(n: &BigInt) -> BigInt {
    let two = BigInt::from(2);
    if *n < two {
        return two;
    }
    // Skips the evens after 2.
    let mut candidate: BigInt = n + 1;
    if candidate.is_even() {
        candidate += 1;
    }
    while !check_is_prime(&candidate) {
        candidate += 2;
    }
    candidate
}

fn list_primes_up_to(n: &BigInt) -> Result<Value, String> {
    if n.is_negative() {
        return Ok(math_list([]));
    }
    let limit = read_limited(n, MAX_PRIMES_LIMIT, "primes")? as usize;
    let mut is_composite = vec![false; limit + 1];
    let mut primes = Vec::new();
    for candidate in 2..=limit {
        if is_composite[candidate] {
            continue;
        }
        primes.push(number(candidate.into()));
        for multiple in (candidate * candidate..=limit).step_by(candidate) {
            is_composite[multiple] = true;
        }
    }
    Ok(math_list(primes))
}

// ---- Factoring ----

/// Pairs of (prime, exponent), the primes rising. factor(1) is empty.
fn factor_integer(n: &BigInt) -> Result<Vec<(BigInt, u32)>, String> {
    check_positive(n, "factor")?;
    let mut primes = Vec::new();
    let mut rest = n.clone();
    // Trial division finds the small primes quickly.
    let mut divisor = BigInt::from(2);
    while divisor < BigInt::from(1000) && &divisor * &divisor <= rest {
        while (&rest % &divisor).is_zero() {
            primes.push(divisor.clone());
            rest /= &divisor;
        }
        divisor += 1;
    }
    split_into_primes(rest, &mut primes);
    primes.sort();
    let mut pairs: Vec<(BigInt, u32)> = Vec::new();
    for prime in primes {
        match pairs.last_mut() {
            Some((last, count)) if *last == prime => *count += 1,
            _ => pairs.push((prime, 1)),
        }
    }
    Ok(pairs)
}

fn split_into_primes(n: BigInt, primes: &mut Vec<BigInt>) {
    if n.is_one() {
        return;
    }
    if check_is_prime(&n) {
        primes.push(n);
        return;
    }
    let factor = find_factor_with_rho(&n);
    split_into_primes(&n / &factor, primes);
    split_into_primes(factor, primes);
}

/// Pollard's rho. The number must be composite.
fn find_factor_with_rho(n: &BigInt) -> BigInt {
    for start in 1u32.. {
        let step = |x: &BigInt| (x * x + start).mod_floor(n);
        let (mut slow, mut fast) = (BigInt::from(2), BigInt::from(2));
        loop {
            slow = step(&slow);
            fast = step(&step(&fast));
            let divisor = (&slow - &fast).abs().gcd(n);
            if divisor == *n {
                break;
            }
            if !divisor.is_one() {
                return divisor;
            }
        }
    }
    unreachable!()
}

fn list_divisors(n: &BigInt) -> Result<Value, String> {
    let mut divisors = vec![BigInt::one()];
    for (prime, count) in factor_integer(n)? {
        let mut grown = Vec::new();
        let mut power = BigInt::one();
        for _ in 0..=count {
            grown.extend(divisors.iter().map(|divisor| divisor * &power));
            power *= &prime;
        }
        if grown.len() > MAX_DIVISORS {
            return Err(format!("{n} has too many divisors to list"));
        }
        divisors = grown;
    }
    divisors.sort();
    Ok(math_list(divisors.into_iter().map(number)))
}

fn compute_totient(n: &BigInt) -> Result<Value, String> {
    let mut total = n.clone();
    for (prime, _) in factor_integer(n)? {
        total = total / &prime * (&prime - 1);
    }
    Ok(number(total))
}

// ---- Counting ----

fn compute_factorial(n: &BigInt) -> Result<Value, String> {
    let count = read_limited(n, MAX_FACTORIAL, "factorial")?;
    Ok(number((1..=count).fold(BigInt::one(), |product, factor| product * factor)))
}

fn compute_binomial(n: &BigInt, k: &BigInt) -> Result<Value, String> {
    if n.is_negative() {
        return Err(format!("binomial expects n from 0, got {n}"));
    }
    if k.is_negative() || k > n {
        return Ok(number(BigInt::zero()));
    }
    // C(n, k) = C(n, n-k), so the loop runs over the smaller side.
    let smaller = k.clone().min(n - k);
    let steps = read_limited(&smaller, MAX_BINOMIAL_STEPS, "binomial")?;
    let mut result = BigInt::one();
    for i in 1..=steps {
        // The result is C(n - steps + i, i) here, so the division is exact.
        result = result * (n - steps + i) / i;
    }
    Ok(number(result))
}

fn compute_fibonacci(n: &BigInt) -> Result<Value, String> {
    let index = read_limited(n, MAX_FIBONACCI, "fibonacci")?;
    // Fast doubling over the bits of the index.
    let (mut current, mut next) = (BigInt::zero(), BigInt::one());
    for bit in (0..64).rev() {
        let doubled = &current * (&next * 2 - &current);
        let squared_sum = &current * &current + &next * &next;
        (current, next) = (doubled, squared_sum);
        if (index >> bit) & 1 == 1 {
            (current, next) = (next.clone(), current + next);
        }
    }
    Ok(number(current))
}

// ---- Modular arithmetic ----

/// Returns (g, u, v) with u*a + v*b = g and g >= 0.
fn extend_gcd(a: &BigInt, b: &BigInt) -> (BigInt, BigInt, BigInt) {
    let result = a.extended_gcd(b);
    if result.gcd.is_negative() {
        (-result.gcd, -result.x, -result.y)
    } else {
        (result.gcd, result.x, result.y)
    }
}

fn find_inverse_mod(a: &BigInt, n: &BigInt) -> Result<BigInt, String> {
    let (g, u, _) = extend_gcd(&a.mod_floor(n), n);
    if !g.is_one() {
        return Err(format!("{a} has no inverse modulo {n}"));
    }
    Ok(u.mod_floor(n))
}

fn compute_inverse_mod(a: &BigInt, n: &BigInt) -> Result<Value, String> {
    check_positive(n, "inverse_mod")?;
    Ok(number(find_inverse_mod(a, n)?))
}

fn compute_power_mod(a: &BigInt, b: &BigInt, n: &BigInt) -> Result<Value, String> {
    check_positive(n, "power_mod")?;
    let (base, exponent) = if b.is_negative() {
        (find_inverse_mod(a, n)?, -b)
    } else {
        (a.mod_floor(n), b.clone())
    };
    Ok(number(base.modpow(&exponent, n)))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn call(name: &str, arguments: &[i64]) -> String {
        let integers: Vec<BigInt> = arguments.iter().map(|n| BigInt::from(*n)).collect();
        match compute_discrete_function(name, &integers) {
            Ok(value) => value.format_for_reading(),
            Err(message) => message,
        }
    }

    #[test]
    fn computes_small_cases() {
        assert_eq!(call("gcd", &[12, 18]), "6");
        assert_eq!(call("mod", &[-7, 3]), "2");
        assert_eq!(call("quotient", &[-7, 3]), "-3");
        assert_eq!(call("fibonacci", &[10]), "55");
        assert_eq!(call("binomial", &[10, 3]), "120");
        assert_eq!(call("totient", &[36]), "12");
        assert_eq!(call("inverse_mod", &[3, 7]), "5");
    }

    #[test]
    fn turns_texts_into_numbers_and_back() {
        let to_number = |text: &str| {
            call_discrete_function(&[
                Value::Symbol("text_to_number".into()),
                Value::build_text(text),
            ])
        };
        let ab = to_number("AB").unwrap();
        assert_eq!(ab.format_for_reading(), "16706");
        let back = call_discrete_function(&[Value::Symbol("number_to_text".into()), ab]).unwrap();
        assert_eq!(back, Value::build_text("AB"));
        let accented = to_number("é ✓").unwrap();
        let back =
            call_discrete_function(&[Value::Symbol("number_to_text".into()), accented]).unwrap();
        assert_eq!(back, Value::build_text("é ✓"));
    }
}
