// Curves arrive as a formula that is 0 on them. Marching squares finds them in the visible area.

import type { CurveFormula, Range } from "../engine/engine_client.ts";

export type PlaneFunction = (x: number, y: number) => number;

const FUNCTIONS = new Map<string, (value: number) => number>([
  ["sin", Math.sin], ["cos", Math.cos], ["tan", Math.tan], ["exp", Math.exp], ["ln", Math.log], ["abs", Math.abs], ["atan", Math.atan],
  ["sqrt", Math.sqrt], ["asin", Math.asin], ["acos", Math.acos],
  ["tanh", Math.tanh], ["sigmoid", (value) => 1 / (1 + Math.exp(-value))], ["relu", (value) => Math.max(0, value)],
  // log(1 + e^v), without the overflow of e^v for a large v.
  ["softplus", (value) => Math.max(value, 0) + Math.log1p(Math.exp(-Math.abs(value)))],
]);

/** How often the search for a crossing cuts an edge in two. */
const HALVINGS = 6;

/** Walks the formula once, so that sampling many points only calls functions. What it does not know has no value anywhere. */
export function compileCurveFormula(formula: CurveFormula): PlaneFunction {
  if (typeof formula === "number") return () => formula;
  if (formula === "x") return (x) => x;
  if (formula === "y") return (_, y) => y;
  if (formula === "π") return () => Math.PI;
  if (typeof formula === "string") return () => NaN;
  const [operator, ...rest] = formula;
  const operands = rest.map(compileCurveFormula);
  const [first, second] = operands;
  if (operator === "+") return (x, y) => operands.reduce((sum, operand) => sum + operand(x, y), 0);
  if (operator === "*") return (x, y) => operands.reduce((product, operand) => product * operand(x, y), 1);
  if (operator === "^" && first && second) return (x, y) => first(x, y) ** second(x, y);
  const apply = typeof operator === "string" ? FUNCTIONS.get(operator) : undefined;
  return apply && first ? (x, y) => apply(first(x, y)) : () => NaN;
}

/** Returns segments, as x1, y1, x2, y2 of each in turn. Squares with a corner that is not finite have none. */
export function sampleCurve(evaluate: PlaneFunction, [startX, endX]: Range, [startY, endY]: Range, columns: number, rows: number): number[] {
  const stepX = (endX - startX) / columns;
  const stepY = (endY - startY) / rows;
  const width = columns + 1;
  const values = new Float64Array(width * (rows + 1));
  for (let row = 0; row <= rows; row += 1) {
    for (let column = 0; column <= columns; column += 1) {
      values[row * width + column] = evaluate(startX + column * stepX, startY + row * stepY);
    }
  }

  const segments: number[] = [];
  /** Where the curve crosses an edge. Null at a pole, where the sign changes without passing 0. */
  const findCrossing = (x1: number, y1: number, value1: number, x2: number, y2: number, value2: number): [number, number] | null => {
    let start = 0, startValue = value1, end = 1, endValue = value2;
    for (let round = 0; round < HALVINGS; round += 1) {
      const middle = (start + end) / 2;
      const value = evaluate(x1 + (x2 - x1) * middle, y1 + (y2 - y1) * middle);
      if (value >= 0 === startValue >= 0) [start, startValue] = [middle, value];
      else [end, endValue] = [middle, value];
    }
    // Closer to a zero the two values come together. Closer to a pole, or at a jump, they do not.
    if (!(Math.abs(startValue - endValue) < Math.abs(value1 - value2))) return null;
    const ratio = start + (end - start) * (startValue / (startValue - endValue));
    return [x1 + (x2 - x1) * ratio, y1 + (y2 - y1) * ratio];
  };
  for (let row = 0; row < rows; row += 1) {
    for (let column = 0; column < columns; column += 1) {
      const corner = row * width + column;
      const bottomLeft = values[corner]!, bottomRight = values[corner + 1]!;
      const topLeft = values[corner + width]!, topRight = values[corner + width + 1]!;
      const isPositive = bottomLeft >= 0;
      if (isPositive === bottomRight >= 0 && isPositive === topLeft >= 0 && isPositive === topRight >= 0) continue;
      if (!Number.isFinite(bottomLeft + bottomRight + topLeft + topRight)) continue;
      const left = startX + column * stepX, right = left + stepX;
      const bottom = startY + row * stepY, top = bottom + stepY;
      const onBottom = isPositive !== bottomRight >= 0 ? findCrossing(left, bottom, bottomLeft, right, bottom, bottomRight) : null;
      const onRight = bottomRight >= 0 !== topRight >= 0 ? findCrossing(right, bottom, bottomRight, right, top, topRight) : null;
      const onTop = topLeft >= 0 !== topRight >= 0 ? findCrossing(left, top, topLeft, right, top, topRight) : null;
      const onLeft = isPositive !== topLeft >= 0 ? findCrossing(left, bottom, bottomLeft, left, top, topLeft) : null;
      const crossings = [onBottom, onRight, onTop, onLeft].filter((crossing) => crossing !== null);
      if (crossings.length === 4) {
        // Two lines cross this square. The value in the middle tells which corners are together.
        const isMiddlePositive = evaluate((left + right) / 2, (bottom + top) / 2) >= 0;
        if (isMiddlePositive === isPositive) segments.push(...onBottom!, ...onRight!, ...onTop!, ...onLeft!);
        else segments.push(...onBottom!, ...onLeft!, ...onTop!, ...onRight!);
      } else if (crossings.length === 2) {
        segments.push(...crossings[0]!, ...crossings[1]!);
      }
    }
  }
  return segments;
}
