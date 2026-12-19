//! Samples numeric functions into lines and triangles.

pub mod contour;
pub mod curve;
pub mod fit;
pub mod glsl;
pub mod grid;
pub mod spherical;
pub mod surface;

/// The visible part of one axis.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Range {
    pub start: f64,
    pub end: f64,
}

impl Range {
    pub fn get_size(self) -> f64 {
        self.end - self.start
    }

    /// Position 0 is the start, and position `count` is the end.
    pub fn locate_step(self, position: usize, count: usize) -> f64 {
        self.start + self.get_size() * position as f64 / count as f64
    }

    pub fn include_value(self, value: f64) -> Self {
        Range { start: self.start.min(value), end: self.end.max(value) }
    }

    /// Colors need two different ends, also for a constant.
    pub fn widen_if_flat(self) -> Self {
        if self.get_size() > 1e-12 * self.start.abs().max(1e-300) {
            return self;
        }
        Range { start: self.start - 1.0, end: self.end + 1.0 }
    }

    pub fn add_margin(self, ratio: f64) -> Self {
        let margin = self.get_size() * ratio;
        Range {
            start: self.start - margin,
            end: self.end + margin,
        }
    }
}

/// Finds where a function crosses zero between two points of opposite signs. Returns None at a
/// jump, like 1/x at 0, where the sign changes without any zero.
fn find_crossing<const AXES: usize>(
    mut evaluate: impl FnMut(&[f64; AXES]) -> f64,
    start: ([f64; AXES], f64),
    end: ([f64; AXES], f64),
) -> Option<[f64; AXES]> {
    // One end may be a pole, and nothing is large next to infinity.
    let largest = [start.1.abs(), end.1.abs()]
        .into_iter()
        .filter(|value| value.is_finite())
        .fold(0.0, f64::max);
    let (mut low, mut high) = (start, end);
    let get_closest = |low: f64, high: f64| low.abs().min(high.abs());
    let mut closest_before = 0.0;
    for step in 0..32 {
        if step == 24 {
            closest_before = get_closest(low.1, high.1);
        }
        let middle: [f64; AXES] = std::array::from_fn(|axis| (low.0[axis] + high.0[axis]) / 2.0);
        let value = evaluate(&middle);
        if value.is_nan() {
            return None;
        }
        if has_positive_side(value) == has_positive_side(low.1) {
            low = (middle, value);
        } else {
            high = (middle, value);
        }
    }
    let closest = if low.1.abs() < high.1.abs() {
        low
    } else {
        high
    };
    // Values keep growing toward a pole.
    let is_shrinking =
        closest.1.abs() <= closest_before || closest.1.abs() <= 1e-3 * get_closest(start.1, end.1);
    (is_shrinking && closest.1.abs() <= largest * 1e-3).then_some(closest.0)
}

/// Zero counts as positive, so that a crossing exactly on a grid point appears once.
fn has_positive_side(value: f64) -> bool {
    value >= 0.0
}

/// From the smallest to the largest finite value. None when there is none.
pub fn measure_ends(values: impl Iterator<Item = f64>) -> Option<Range> {
    values.filter(|value| value.is_finite()).fold(None, |ends, value| {
        Some(ends.map_or(Range { start: value, end: value }, |ends: Range| ends.include_value(value)))
    })
}

/// A range that shows most values, with some room around them.
pub fn choose_value_range(values: impl Iterator<Item = f64>) -> Range {
    choose_shown_range(values).add_margin(0.08)
}

/// Picks a range that shows most values, so that the spikes of 1/x do not flatten the rest.
pub fn choose_shown_range(values: impl Iterator<Item = f64>) -> Range {
    let mut values: Vec<f64> = values.filter(|value| value.is_finite()).collect();
    if values.is_empty() {
        return Range {
            start: -1.0,
            end: 1.0,
        };
    }
    values.sort_by(f64::total_cmp);
    let pick_value = |ratio: f64| values[((values.len() - 1) as f64 * ratio).round() as usize];
    let whole = Range {
        start: pick_value(0.0),
        end: pick_value(1.0),
    };
    let central = Range {
        start: pick_value(0.04),
        end: pick_value(0.96),
    };
    let chosen = if whole.get_size() <= 4.0 * central.get_size() {
        whole
    } else {
        central
    };
    chosen.widen_if_flat()
}
