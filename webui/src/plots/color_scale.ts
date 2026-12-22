// Turns values into colors, and draws the bar that explains them.

import { createElement } from "../shared/dom_helpers.ts";
import type { Range } from "../engine/engine_client.ts";
import { listTicks } from "./axis_ticks.ts";
import type { TextureItem } from "./space_renderer.ts";

/** Gray is 0. Both sides get lighter away from it, at the same pace. */
const BELOW_ZERO = ["#383838", "#1757ac", "#338ced", "#b6d5f8"];
const ABOVE_ZERO = ["#383838", "#9c2f30", "#e5605c", "#fbc9c2"];
/** For values on one side of 0: from low to high. */
const ONE_SIDE = ["#0e3d7e", "#1b64be", "#338ced", "#84b9f3", "#e3f0fe"];
const STEPS = 512;

/** From 0 to 255. */
type Color = [red: number, green: number, blue: number];

export class ColorScale {
  /** Red, green and blue from 0 to 255 for each step between `low` and `high`. */
  private readonly table = new Uint8ClampedArray((STEPS + 1) * 3);
  /** Then gray is 0, and the scale goes as far on both sides. */
  readonly hasBothSides: boolean;
  private readonly low: number;
  private readonly high: number;

  constructor(readonly range: Range) {
    const [start, end] = range;
    const hasBothSides = Math.min(-start, end) > 0.02 * (end - start);
    this.hasBothSides = hasBothSides;
    const reach = Math.max(-start, end);
    [this.low, this.high] = hasBothSides ? [-reach, reach] : range;
    for (let step = 0; step <= STEPS; step += 1) {
      const ratio = step / STEPS;
      const color = !hasBothSides ? mixStops(ONE_SIDE, ratio)
        : ratio < 0.5 ? mixStops(BELOW_ZERO, 1 - 2 * ratio) : mixStops(ABOVE_ZERO, 2 * ratio - 1);
      this.table.set(color, step * 3);
    }
  }

  /** How far a value is along the scale: from -1 to 1 around 0, or from 0 to 1 on one side of it. */
  measureStrength(value: number): number {
    const strength = this.hasBothSides ? value / this.high : (value - this.low) / (this.high - this.low);
    return Math.max(this.hasBothSides ? -1 : 0, Math.min(1, strength));
  }

  /** The value with that strength, from 0 to 1. */
  findValue(strength: number): number {
    return this.hasBothSides ? strength * this.high : this.low + strength * (this.high - this.low);
  }

  /** The colors from low to high, for a shader. */
  createTexture(): TextureItem {
    const texels = new Uint8Array((STEPS + 1) * 4).fill(255);
    for (let step = 0; step <= STEPS; step += 1) texels.set(this.table.subarray(step * 3, step * 3 + 3), step * 4);
    return { kind: "colors", sides: [STEPS + 1, 1, 1], texels };
  }

  /** Values beyond the scale get its end colors. */
  getColor(value: number): Color {
    const ratio = (value - this.low) / (this.high - this.low);
    const start = Math.round(Math.max(0, Math.min(1, ratio)) * STEPS) * 3;
    return [this.table[start] ?? 0, this.table[start + 1] ?? 0, this.table[start + 2] ?? 0];
  }
}

function mixStops(stops: string[], ratio: number): Color {
  const position = ratio * (stops.length - 1);
  const index = Math.min(stops.length - 2, Math.floor(position));
  const [from, to] = [readHexColor(stops[index] ?? ""), readHexColor(stops[index + 1] ?? "")];
  const mixPart = (part: 0 | 1 | 2) => from[part] + (to[part] - from[part]) * (position - index);
  return [mixPart(0), mixPart(1), mixPart(2)];
}

export function readHexColor(text: string): Color {
  const number = Number.parseInt(text.slice(1), 16);
  return [number >> 16, (number >> 8) & 255, number & 255];
}

/** From sRGB to the linear parts, from 0 to 1, that lights multiply. */
export function decodeColor([red, green, blue]: Color): Color {
  const decodePart = (part: number) => (part / 255 <= 0.04045 ? part / 255 / 12.92 : ((part / 255 + 0.055) / 1.055) ** 2.4);
  return [decodePart(red), decodePart(green), decodePart(blue)];
}

/** A vertical bar of the colors, with the values next to it. */
export function createColorBar(range: Range): HTMLElement {
  const scale = new ColorScale(range);
  const [start, end] = range;
  const colors = Array.from({ length: 41 }, (_, index) => `rgb(${scale.getColor(start + ((end - start) * index) / 40).join(" ")})`);
  const labels = listTicks(range, 6).map(({ value, label }) =>
    createElement("span", { style: `bottom: ${((value - start) / (end - start)) * 100}%` }, label));
  return createElement("div", { class: "color-bar", "aria-label": `Colors from ${start} to ${end}` },
    createElement("div", { class: "color-bar-colors", style: `background: linear-gradient(to top, ${colors.join(", ")})` }),
    createElement("div", { class: "color-bar-labels" }, ...labels));
}
