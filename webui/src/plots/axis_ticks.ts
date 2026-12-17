import type { Range } from "../engine/engine_client.ts";

export interface Tick { value: number; label: string }

/** Round numbers inside the range: steps of 1, 2 or 5 times a power of ten. */
export function listTicks([start, end]: Range, wantedCount: number): Tick[] {
  const roughStep = (end - start) / Math.max(1, wantedCount);
  const power = 10 ** Math.floor(Math.log10(roughStep));
  const step = [1, 2, 5, 10].map((factor) => factor * power).find((candidate) => candidate >= roughStep) ?? roughStep;
  const ticks: Tick[] = [];
  const first = Math.ceil(start / step);
  for (let index = first; index * step <= end && ticks.length < 100; index += 1) {
    ticks.push({ value: index * step, label: formatTick(index * step, step) });
  }
  return ticks;
}

function formatTick(value: number, step: number): string {
  if (value === 0) return "0";
  const size = Math.abs(value);
  if (size >= 1e6 || size < 1e-4) return value.toExponential(Math.max(0, Math.round(Math.log10(size / step)))).replace("e+", "e").replaceAll("-", "−");
  const decimals = Math.max(0, Math.ceil(-Math.log10(step) - 1e-9));
  return value.toFixed(decimals).replaceAll("-", "−");
}

/** Enough digits to tell neighboring pixels apart. */
export function formatReading(value: number): string {
  if (!Number.isFinite(value)) return "undefined";
  const size = Math.abs(value);
  const text = size !== 0 && (size >= 1e7 || size < 1e-4) ? value.toExponential(3) : String(Number(value.toPrecision(5)));
  return text.replaceAll("-", "−");
}
