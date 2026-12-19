// `price = slider(100, 50, 150)`: the page reads the sliders from the source of a cell, and
// moving one rewrites its first number.

import { chooseDragStep, listStatements, NUMBER, readNumber } from "../geometry/point_literal.ts";

export interface SliderLiteral {
  name: string;
  value: number;
  start: number;
  end: number;
  step: number;
  /** Where the source holds the value. */
  span: { start: number; end: number };
}

const SLIDER = new RegExp(
  String.raw`^(\s*([\p{L}_][\p{L}\p{N}_]*)\s*=\s*slider\(\s*)(${NUMBER})\s*,\s*(${NUMBER})\s*,\s*(${NUMBER})\s*(?:,\s*(${NUMBER})\s*)?\)\s*$`, "u");

export function listSliderLiterals(source: string): SliderLiteral[] {
  return listStatements(source).flatMap(({ start: position, code }) => {
    const match = SLIDER.exec(code);
    if (!match) return [];
    const [, opening = "", name = "", value = "", low = "", high = "", step] = match;
    const [start, end] = [readNumber(low), readNumber(high)];
    if (!(start < end)) return [];
    const valueStart = position + opening.length;
    return [{
      name, start, end, value: readNumber(value),
      step: step && readNumber(step) > 0 ? readNumber(step) : chooseDragStep((end - start) / 500),
      span: { start: valueStart, end: valueStart + value.length },
    }];
  });
}

/** Null when the source has no such slider any more. */
export function rewriteSliderValue(source: string, name: string, value: string): string | null {
  const literal = listSliderLiterals(source).filter((slider) => slider.name === name).at(-1);
  return literal ? source.slice(0, literal.span.start) + value + source.slice(literal.span.end) : null;
}

/** As short as the step allows: 0.30000000000000004 is 0.3. */
export function writeSliderValue(value: number, { start, step }: SliderLiteral): string {
  const decimals = Math.min(12, Math.max(countDecimals(start), countDecimals(step)));
  return String(Number(value.toFixed(decimals)));
}

function countDecimals(value: number): number {
  for (let decimals = 0; decimals < 12; decimals += 1) if (Math.abs(Number(value.toFixed(decimals)) - value) < 1e-12) return decimals;
  return 12;
}
