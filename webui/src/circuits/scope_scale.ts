// The arithmetic of the scope: 1-2-5 scales, auto setup, trigger, SI prefixes. No DOM here, so tests can run it.

import type { ScopeRun } from "../engine/engine_client.ts";

export const DIVISIONS_ACROSS = 10;
export const DIVISIONS_UP = 8;

const MANTISSAS = [1, 2, 5] as const;

/** Lists the 1-2-5 step at `index`: index 0 is 1, 1 is 2, 2 is 5, 3 is 10, -1 is 0.5. */
export function readStepAtIndex(index: number): number {
  const decade = Math.floor(index / 3);
  const mantissa = MANTISSAS[index - decade * 3] ?? 1;
  return mantissa * 10 ** decade;
}

/** Finds the index of the smallest 1-2-5 step that is at least `value`. */
export function findStepIndexAtLeast(value: number): number {
  if (!(value > 0) || !Number.isFinite(value)) return 0;
  let index = Math.floor(Math.log10(value)) * 3 - 1;
  // A small tolerance keeps 5 from becoming 10 because of rounding.
  while (readStepAtIndex(index) < value * (1 - 1e-9)) index++;
  return index;
}

/** Finds the index of the 1-2-5 step nearest to `value` (in ratio). */
export function findNearestStepIndex(value: number): number {
  const above = findStepIndexAtLeast(value);
  const below = above - 1;
  return value / readStepAtIndex(below) < readStepAtIndex(above) / value ? below : above;
}

export interface ValueRange { minimum: number; maximum: number }

/** Finds the lowest and highest finite values, or null when there are none. */
export function measureValueRange(values: readonly number[], from = 0, to = values.length): ValueRange | null {
  let minimum = Infinity;
  let maximum = -Infinity;
  for (let index = Math.max(0, from); index < Math.min(to, values.length); index++) {
    const value = values[index] ?? NaN;
    if (!Number.isFinite(value)) continue;
    if (value < minimum) minimum = value;
    if (value > maximum) maximum = value;
  }
  return minimum <= maximum ? { minimum, maximum } : null;
}

export interface ChannelSetting {
  /** Index of the 1-2-5 step of the volts per division. */
  scaleIndex: number;
  /** The value at the middle line of the screen. */
  center: number;
  /** Where that middle line is, in divisions above the screen center: lanes when channels are stacked. */
  lane: number;
}

/**
 * Picks volts per division and a center so the signal fills about three quarters of its room.
 * `room` is the height in divisions the channel may use (8 alone, less when channels are stacked).
 */
export function pickChannelSetting(range: ValueRange | null, room = DIVISIONS_UP, lane = 0): ChannelSetting {
  if (!range) return { scaleIndex: 0, center: 0, lane };
  const span = range.maximum - range.minimum;
  const peak = Math.max(Math.abs(range.maximum), Math.abs(range.minimum));
  // A flat signal still gets a scale that shows its level.
  const wanted = span > peak * 1e-6 ? span / (room * 0.75) : (peak || 1) / (room / 2);
  const scaleIndex = findStepIndexAtLeast(wanted);
  const step = readStepAtIndex(scaleIndex);
  const middle = (range.maximum + range.minimum) / 2;
  // Keeps the center on a half division, and on 0 when the signal goes around 0 anyway.
  const fitsAroundZero = peak <= step * (room / 2) * 0.95;
  const center = fitsAroundZero ? 0 : Math.round(middle / (step / 2)) * (step / 2);
  return { scaleIndex, center, lane };
}

/** Splits the screen in lanes when there are more than two channels, so their traces do not pile up. */
export function pickChannelSettings(ranges: (ValueRange | null)[]): ChannelSetting[] {
  if (ranges.length <= 2) return ranges.map((range) => pickChannelSetting(range));
  const room = DIVISIONS_UP / ranges.length;
  return ranges.map((range, index) => pickChannelSetting(range, room, DIVISIONS_UP / 2 - room * (index + 0.5)));
}

/**
 * Picks the time per division that shows `duration` on the ten divisions: a 1-2-5 step,
 * or the exact fit when the next 1-2-5 step would leave more than a quarter of the screen empty.
 */
export function pickSecondsPerDivision(duration: number): number {
  const exact = duration / DIVISIONS_ACROSS;
  const step = readStepAtIndex(findStepIndexAtLeast(exact));
  return exact / step < 0.75 ? Number(exact.toPrecision(2)) : step;
}

/** Steps a scale to the next 1-2-5 value up (change 1) or down (change -1), from a 1-2-5 value or one in between. */
export function stepScale(value: number, change: number): number {
  const above = findStepIndexAtLeast(value);
  const isOnStep = Math.abs(readStepAtIndex(above) / value - 1) < 1e-6;
  if (isOnStep) return readStepAtIndex(above + change);
  return readStepAtIndex(change > 0 ? above : above - 1);
}

/** Measures how long a run lasts, from its first to past its last sample. */
export function measureRunDuration(run: ScopeRun): number {
  const count = run.values[0]?.length ?? 0;
  return count * run.step;
}

/**
 * Finds the first sample where `values` crosses its middle level going up, after `from`, for a steady trigger.
 * Returns null when it never does (a flat signal).
 */
export function findRisingCrossing(values: readonly number[], from = 0, to = values.length): number | null {
  const range = measureValueRange(values, from, to);
  if (!range || range.maximum - range.minimum <= Math.abs(range.maximum) * 1e-9) return null;
  const level = (range.maximum + range.minimum) / 2;
  for (let index = Math.max(1, from); index < Math.min(to, values.length); index++) {
    const before = values[index - 1] ?? NaN;
    const after = values[index] ?? NaN;
    if (before < level && after >= level) return index;
  }
  return null;
}

const PREFIXES: [number, string][] = [[1e9, "G"], [1e6, "M"], [1e3, "k"], [1, ""], [1e-3, "m"], [1e-6, "µ"], [1e-9, "n"], [1e-12, "p"]];

/** Writes a value with an SI prefix and its unit: 0.005 s is "5 ms", 2 V is "2 V". A unitless value has no prefix past 1000. */
export function formatWithPrefix(value: number, unit: string, digits = 3): string {
  if (value === 0 || !Number.isFinite(value)) return `${value === 0 ? 0 : value}${unit ? ` ${unit}` : ""}`;
  const size = Math.abs(value);
  if (!unit) return trimNumber(value, digits);
  const [factor, prefix] = PREFIXES.find(([factor]) => size >= factor * 0.9999) ?? PREFIXES[PREFIXES.length - 1] ?? [1, ""];
  return `${trimNumber(value / factor, digits)} ${prefix}${unit}`;
}

/** Writes a number with at most `digits` significant digits, without trailing zeros, and a real minus sign. */
export function trimNumber(value: number, digits = 3): string {
  const text = Number(value.toPrecision(digits)).toString();
  return text.replace("-", "−");
}

/** Writes a scale for the readout: "2 V/div", or "0.5/div" for a unitless channel. */
export function formatPerDivision(step: number, unit: string): string {
  return `${formatWithPrefix(step, unit)}/div`;
}

/** Names a pair of channels by the words their labels share, or joins them: "received I" and "received Q" make "received". */
export function nameChannelPair(first: string, second: string): string {
  const firstWords = first.split(" ");
  const secondWords = second.split(" ");
  let shared = 0;
  while (shared < firstWords.length - 1 && firstWords[shared] === secondWords[shared]) shared++;
  return shared > 0 ? firstWords.slice(0, shared).join(" ") : `${first} · ${second}`;
}
