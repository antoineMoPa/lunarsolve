//! Random numbers for sampling and noise: splitmix64.

use std::sync::atomic::{AtomicU64, Ordering};

/// splitmix64. Each call of `measure` takes a new seed. Native builds mix in the clock;
/// the browser build has no clock here, so it repeats from one page load to the next.
pub struct RandomNumbers {
    state: u64,
}

static NEXT_SEED: AtomicU64 = AtomicU64::new(0);

impl RandomNumbers {
    pub fn start_new() -> Self {
        let count = NEXT_SEED.fetch_add(0x9E37_79B9_7F4A_7C15, Ordering::Relaxed);
        RandomNumbers { state: count ^ read_clock_seed() }
    }

    /// The same seed gives the same numbers.
    pub fn start_with_seed(seed: u64) -> Self {
        RandomNumbers { state: seed.wrapping_mul(0x2545_F491_4F6C_DD1D) }
    }

    pub fn next_unit(&mut self) -> f64 {
        self.state = self.state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut mixed = self.state;
        mixed = (mixed ^ (mixed >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        mixed = (mixed ^ (mixed >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        mixed ^= mixed >> 31;
        (mixed >> 11) as f64 / (1u64 << 53) as f64
    }
}

#[cfg(not(target_arch = "wasm32"))]
fn read_clock_seed() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos() as u64)
}

#[cfg(target_arch = "wasm32")]
fn read_clock_seed() -> u64 {
    0x2545_F491_4F6C_DD1D
}

