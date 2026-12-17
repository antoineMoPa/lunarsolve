//! Exact fractions of any size.

use std::cmp::Ordering;
use std::fmt;
use std::rc::Rc;

use num_bigint::{BigInt, Sign};
use num_integer::Integer;
use num_traits::ToPrimitive;

/// Always in lowest terms with a positive denominator, and Small whenever it fits,
/// so `==` is numeric equality.
#[derive(Debug, Clone)]
pub struct Rational(Size, u8);

/// Equality ignores the approximate mark: 0.5 typed and 0.5 from approx are the same number.
impl PartialEq for Rational {
    fn eq(&self, other: &Self) -> bool {
        self.0 == other.0
    }
}

impl Eq for Rational {}

#[derive(Debug, Clone, PartialEq, Eq)]
enum Size {
    Small { numerator: i64, denominator: i64 },
    Big(Rc<BigFraction>),
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct BigFraction {
    numerator: BigInt,
    denominator: BigInt,
}

/// The parts of two Small numbers, widened: an i128 holds any `a * b + c * d` made of them.
struct SmallPair {
    left: (i128, i128),
    right: (i128, i128),
}

impl Rational {
    pub const ZERO: Rational = Rational(Size::Small {
        numerator: 0,
        denominator: 1,
    }, 0);
    pub const ONE: Rational = Rational(Size::Small {
        numerator: 1,
        denominator: 1,
    }, 0);

    /// The denominator must not be zero.
    fn reduce_small(numerator: i128, denominator: i128) -> Self {
        let divisor = if denominator == 1 {
            1
        } else {
            numerator.gcd(&denominator)
        };
        let divisor = if denominator < 0 { -divisor } else { divisor };
        let (numerator, denominator) = (numerator / divisor, denominator / divisor);
        match (i64::try_from(numerator), i64::try_from(denominator)) {
            (Ok(numerator), Ok(denominator)) => Rational(Size::Small {
                numerator,
                denominator,
            }, 0),
            _ => Rational(Size::Big(Rc::new(BigFraction {
                numerator: numerator.into(),
                denominator: denominator.into(),
            })), 0),
        }
    }

    /// The denominator must not be zero.
    fn reduce_big(numerator: BigInt, denominator: BigInt) -> Self {
        // Whole numbers are already reduced, and a big gcd is slow.
        let (numerator, denominator) = if denominator == BigInt::from(1) {
            (numerator, denominator)
        } else {
            let mut divisor = numerator.gcd(&denominator);
            if denominator.sign() == Sign::Minus {
                divisor = -divisor;
            }
            (numerator / &divisor, denominator / &divisor)
        };
        match (i64::try_from(&numerator), i64::try_from(&denominator)) {
            (Ok(numerator), Ok(denominator)) => Rational(Size::Small {
                numerator,
                denominator,
            }, 0),
            _ => Rational(Size::Big(Rc::new(BigFraction {
                numerator,
                denominator,
            })), 0),
        }
    }

    fn pair_small(&self, other: &Self) -> Option<SmallPair> {
        match (&self.0, &other.0) {
            (
                Size::Small {
                    numerator: a,
                    denominator: b,
                },
                Size::Small {
                    numerator: c,
                    denominator: d,
                },
            ) => Some(SmallPair {
                left: (i128::from(*a), i128::from(*b)),
                right: (i128::from(*c), i128::from(*d)),
            }),
            _ => None,
        }
    }

    fn widen_to_big(&self) -> BigFraction {
        match &self.0 {
            Size::Small {
                numerator,
                denominator,
            } => BigFraction {
                numerator: (*numerator).into(),
                denominator: (*denominator).into(),
            },
            Size::Big(fraction) => (**fraction).clone(),
        }
    }

    /// Reads `12`, `-3`, `0.25` or `1/3`. All of them are exact.
    pub fn parse_literal(text: &str) -> Result<Self, String> {
        let parse_digits = |digits: &str| -> Result<BigInt, String> {
            let is_valid = !digits.is_empty() && digits.bytes().all(|byte| byte.is_ascii_digit());
            let parsed = if is_valid { digits.parse().ok() } else { None };
            parsed.ok_or_else(|| format!("{text} is not a valid number"))
        };

        let (is_negative, unsigned) = match text.strip_prefix('-') {
            Some(rest) => (true, rest),
            None => (false, text),
        };
        let (numerator, denominator) = if let Some((top, bottom)) = unsigned.split_once('/') {
            (parse_digits(top)?, parse_digits(bottom)?)
        } else if let Some((whole, decimals)) = unsigned.split_once('.') {
            parse_digits(whole)?;
            parse_digits(decimals)?;
            let scale = format!("1{}", "0".repeat(decimals.len()));
            (
                parse_digits(&format!("{whole}{decimals}"))?,
                parse_digits(&scale)?,
            )
        } else {
            (parse_digits(unsigned)?, 1.into())
        };
        if denominator.sign() == Sign::NoSign {
            return Err("division by zero".to_string());
        }
        Ok(Self::reduce_big(
            if is_negative { -numerator } else { numerator },
            denominator,
        ))
    }

    /// Returns None for a fraction.
    pub fn to_big_integer(&self) -> Option<BigInt> {
        let fraction = self.widen_to_big();
        (fraction.denominator == BigInt::from(1)).then_some(fraction.numerator)
    }

    pub fn from_big_integer(integer: BigInt) -> Self {
        Self::reduce_big(integer, 1.into())
    }

    pub fn from_count(count: usize) -> Self {
        Self::reduce_big(count.into(), 1.into())
    }

    /// Returns None for a fraction, a negative number or a huge one.
    pub fn to_index(&self) -> Option<usize> {
        match &self.0 {
            Size::Small {
                numerator,
                denominator: 1,
            } => usize::try_from(*numerator).ok(),
            _ => None,
        }
    }

    /// Returns None for a fraction, or beyond 32 bits.
    pub fn to_small_integer(&self) -> Option<i32> {
        match &self.0 {
            Size::Small {
                numerator,
                denominator: 1,
            } => i32::try_from(*numerator).ok(),
            _ => None,
        }
    }

    /// The closest floating point number, or infinity.
    pub fn to_float(&self) -> f64 {
        match &self.0 {
            Size::Small {
                numerator,
                denominator,
            } => *numerator as f64 / *denominator as f64,
            Size::Big(fraction) => {
                // Drops the low bits of both sides, because each alone may not fit in a float.
                let bits = fraction.numerator.bits().max(fraction.denominator.bits());
                let excess = bits.saturating_sub(1000);
                let shrink_part = |part: &BigInt| (part >> excess).to_f64().unwrap_or(f64::NAN);
                shrink_part(&fraction.numerator) / shrink_part(&fraction.denominator)
            }
        }
    }

    pub fn get_numerator(&self) -> Self {
        Self::reduce_big(self.widen_to_big().numerator, 1.into())
    }

    pub fn get_denominator(&self) -> Self {
        Self::reduce_big(self.widen_to_big().denominator, 1.into())
    }

    pub fn round_down(&self) -> Self {
        let BigFraction {
            numerator,
            denominator,
        } = self.widen_to_big();
        Self::reduce_big(numerator.div_floor(&denominator), 1.into())
    }

    pub fn negate_number(&self) -> Self {
        Self::ZERO.subtract_number(self)
    }

    /// The digits of an approximate number, or 0 for an exact one.
    pub fn get_approximate_digits(&self) -> u8 {
        self.1
    }

    /// The same value, marked as approximate: it prints as a decimal with that many digits.
    pub fn mark_approximate(&self, digits: u8) -> Self {
        Rational(self.0.clone(), digits)
    }

    /// The result of arithmetic is approximate when one of the two numbers was. It keeps a few
    /// guard digits, so that a loop on approximate numbers does not grow huge fractions.
    fn mark_like_both(&self, other: &Self, result: Self) -> Self {
        match self.1.max(other.1) {
            0 => result,
            digits => result
                .round_to_digits(u32::from(digits) + 5)
                .mark_approximate(digits),
        }
    }

    /// Rounds to that many significant digits. Zero stays zero.
    pub fn round_to_digits(&self, digits: u32) -> Self {
        let BigFraction { numerator, denominator } = self.widen_to_big();
        if numerator.sign() == Sign::NoSign {
            return Self::ZERO;
        }
        let scale = Self::find_decimal_scale(&numerator, &denominator, digits);
        let ten = BigInt::from(10);
        let (up, down) = if scale >= 0 {
            (ten.pow(scale as u32), BigInt::from(1))
        } else {
            (BigInt::from(1), ten.pow((-scale) as u32))
        };
        let scaled = Self::round_fraction(&(numerator * &up), &(denominator * &down));
        Self::reduce_big(scaled * &down, up)
    }

    /// The power of ten that turns the number into one with `digits` digits before the point.
    fn find_decimal_scale(numerator: &BigInt, denominator: &BigInt, digits: u32) -> i64 {
        let magnitude = |bigint: &BigInt| i64::try_from(bigint.magnitude().to_string().len()).unwrap_or(0);
        let mut exponent = magnitude(numerator) - magnitude(denominator);
        // The estimate is off by one at most: check it against the real size.
        let ten = BigInt::from(10);
        let at_least = |exponent: i64| {
            let (n, d) = if exponent >= 0 {
                (numerator.clone(), denominator * ten.pow(exponent as u32))
            } else {
                (numerator * ten.pow((-exponent) as u32), denominator.clone())
            };
            n.magnitude() >= d.magnitude()
        };
        // The number is at least 10^(exponent - 1) when the estimate is right.
        if !at_least(exponent - 1) {
            exponent -= 1;
        } else if at_least(exponent) {
            exponent += 1;
        }
        i64::from(digits) - exponent
    }

    /// Rounds half away from zero.
    fn round_fraction(numerator: &BigInt, denominator: &BigInt) -> BigInt {
        let two = BigInt::from(2);
        let doubled = numerator * &two + if numerator.sign() == Sign::Minus { -denominator } else { denominator.clone() };
        let quotient = &doubled / (denominator * &two);
        quotient
    }

    /// The decimal text of an approximate number: 1.414213562, trailing zeros trimmed.
    pub fn format_as_decimal(&self) -> String {
        let digits = u32::from(self.1.max(1));
        let rounded = self.round_to_digits(digits);
        let BigFraction { numerator, denominator } = rounded.widen_to_big();
        if numerator.sign() == Sign::NoSign {
            return "0".to_string();
        }
        // The denominator of a rounded number only has the factors 2 and 5.
        let mut places = 0u32;
        let ten = BigInt::from(10);
        while (&numerator * ten.pow(places)) % &denominator != BigInt::from(0) {
            places += 1;
        }
        let whole = &numerator * ten.pow(places) / &denominator;
        let sign = if whole.sign() == Sign::Minus { "-" } else { "" };
        let mut text = whole.magnitude().to_string();
        if places > 0 {
            let places = places as usize;
            if text.len() <= places {
                text = format!("{}{text}", "0".repeat(places + 1 - text.len()));
            }
            text.insert(text.len() - places, '.');
        }
        format!("{sign}{text}")
    }

    pub fn add_number(&self, other: &Self) -> Self {
        self.mark_like_both(other, self.add_number_exactly(other))
    }

    fn add_number_exactly(&self, other: &Self) -> Self {
        if let Some(SmallPair {
            left: (a, b),
            right: (c, d),
        }) = self.pair_small(other)
        {
            return Self::reduce_small(a * d + c * b, b * d);
        }
        let (left, right) = (self.widen_to_big(), other.widen_to_big());
        Self::reduce_big(
            left.numerator * &right.denominator + right.numerator * &left.denominator,
            left.denominator * right.denominator,
        )
    }

    pub fn subtract_number(&self, other: &Self) -> Self {
        self.mark_like_both(other, self.subtract_number_exactly(other))
    }

    fn subtract_number_exactly(&self, other: &Self) -> Self {
        if let Some(SmallPair {
            left: (a, b),
            right: (c, d),
        }) = self.pair_small(other)
        {
            return Self::reduce_small(a * d - c * b, b * d);
        }
        let (left, right) = (self.widen_to_big(), other.widen_to_big());
        Self::reduce_big(
            left.numerator * &right.denominator - right.numerator * &left.denominator,
            left.denominator * right.denominator,
        )
    }

    pub fn multiply_number(&self, other: &Self) -> Self {
        self.mark_like_both(other, self.multiply_number_exactly(other))
    }

    fn multiply_number_exactly(&self, other: &Self) -> Self {
        if let Some(SmallPair {
            left: (a, b),
            right: (c, d),
        }) = self.pair_small(other)
        {
            return Self::reduce_small(a * c, b * d);
        }
        let (left, right) = (self.widen_to_big(), other.widen_to_big());
        Self::reduce_big(
            left.numerator * right.numerator,
            left.denominator * right.denominator,
        )
    }

    pub fn divide_number(&self, other: &Self) -> Result<Self, String> {
        let quotient = self.divide_number_exactly(other)?;
        Ok(self.mark_like_both(other, quotient))
    }

    fn divide_number_exactly(&self, other: &Self) -> Result<Self, String> {
        if *other == Self::ZERO {
            return Err("division by zero".to_string());
        }
        if let Some(SmallPair {
            left: (a, b),
            right: (c, d),
        }) = self.pair_small(other)
        {
            return Ok(Self::reduce_small(a * d, b * c));
        }
        let (left, right) = (self.widen_to_big(), other.widen_to_big());
        Ok(Self::reduce_big(
            left.numerator * right.denominator,
            left.denominator * right.numerator,
        ))
    }

    pub fn compare_number(&self, other: &Self) -> Ordering {
        if let Some(SmallPair {
            left: (a, b),
            right: (c, d),
        }) = self.pair_small(other)
        {
            return (a * d).cmp(&(c * b));
        }
        let (left, right) = (self.widen_to_big(), other.widen_to_big());
        (left.numerator * right.denominator).cmp(&(right.numerator * left.denominator))
    }
}

impl fmt::Display for Rational {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        let BigFraction {
            numerator,
            denominator,
        } = self.widen_to_big();
        if self.1 > 0 {
            write!(f, "{}", self.format_as_decimal())
        } else if denominator == 1.into() {
            write!(f, "{numerator}")
        } else {
            write!(f, "{numerator}/{denominator}")
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Values around the limits where a number switches between Small and Big.
    fn list_edge_numbers() -> Vec<Rational> {
        let edges = [0, 1, 6, i128::from(i64::MAX), 1 << 63, 1 << 100];
        let signed: Vec<i128> = edges.iter().flat_map(|edge| [*edge, -*edge]).collect();
        let mut numbers = Vec::new();
        for &numerator in &signed {
            for &denominator in signed.iter().filter(|denominator| **denominator != 0) {
                numbers.push(Rational::reduce_big(numerator.into(), denominator.into()));
            }
        }
        numbers
    }

    fn assert_canonical(number: &Rational) {
        let BigFraction {
            numerator,
            denominator,
        } = number.widen_to_big();
        assert_eq!(denominator.sign(), Sign::Plus);
        assert_eq!(numerator.gcd(&denominator), 1.into());
        let fits = i64::try_from(&numerator).is_ok() && i64::try_from(&denominator).is_ok();
        assert_eq!(matches!(number.0, Size::Small { .. }), fits, "{number}");
    }

    /// Checks every operation against the textbook formula computed only with big integers.
    #[test]
    fn matches_big_integer_formulas() {
        let numbers = list_edge_numbers();
        for x in &numbers {
            assert_eq!(Rational::parse_literal(&x.to_string()).as_ref(), Ok(x));
            for y in &numbers {
                let (a, b) = (x.widen_to_big().numerator, x.widen_to_big().denominator);
                let (c, d) = (y.widen_to_big().numerator, y.widen_to_big().denominator);
                let mut cases = vec![
                    (x.add_number(y), &a * &d + &c * &b, &b * &d),
                    (x.subtract_number(y), &a * &d - &c * &b, &b * &d),
                    (x.multiply_number(y), &a * &c, &b * &d),
                ];
                match x.divide_number(y) {
                    Ok(quotient) => cases.push((quotient, &a * &d, &b * &c)),
                    Err(_) => assert_eq!(*y, Rational::ZERO),
                }
                for (result, numerator, denominator) in cases {
                    assert_canonical(&result);
                    let result = result.widen_to_big();
                    assert_eq!(
                        result.numerator * denominator,
                        numerator * result.denominator
                    );
                }
                assert_eq!(x.compare_number(y), (&a * &d).cmp(&(&c * &b)));
                assert_eq!(x == y, x.compare_number(y).is_eq());
            }
        }
    }
}
