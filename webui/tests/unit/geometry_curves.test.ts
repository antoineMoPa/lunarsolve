import assert from "node:assert/strict";
import { test } from "node:test";

import type { CurveFormula } from "../../src/engine/engine_client.ts";
import { compileCurveFormula, sampleCurve } from "../../src/geometry/curve_sampling.ts";

const circle: CurveFormula = ["+", ["^", "x", 2], ["^", "y", 2], -4];
const sample = (formula: CurveFormula, columns = 100) => sampleCurve(compileCurveFormula(formula), [-3, 3], [-3, 3], columns, columns);

test("evaluates nested formulas", () => {
  assert.equal(compileCurveFormula(circle)(3, 4), 21);
  assert.equal(compileCurveFormula(["*", 2, "x", ["cos", "π"], ["abs", "y"]])(3, -4), -24);
  assert.equal(compileCurveFormula(["ln", ["exp", "y"]])(0, 2), 2);
  assert.equal(compileCurveFormula(["tanh", "x"])(0.5, 0), Math.tanh(0.5));
  assert.equal(compileCurveFormula(["sigmoid", "x"])(0, 0), 0.5);
  assert.equal(compileCurveFormula(["relu", "x"])(-2, 0), 0);
  assert.equal(compileCurveFormula(["softplus", "x"])(1000, 0), 1000);
});

test("what it does not know is not finite, and draws nothing", () => {
  for (const formula of ["ⅈ", ["gamma", "x"], ["constructor", "x"], ["+", "x", "ⅈ"], []] as CurveFormula[]) {
    assert.ok(Number.isNaN(compileCurveFormula(formula)(1, 1)), JSON.stringify(formula));
    assert.deepEqual(sample(formula), []);
  }
});

test("samples points near the curve, all around", () => {
  const ends = sample(circle);
  assert.ok(ends.length / 4 > 100);
  let length = 0;
  for (let index = 0; index < ends.length; index += 4) {
    const [x1, y1, x2, y2] = ends.slice(index, index + 4) as [number, number, number, number];
    assert.ok(Math.abs(Math.hypot(x1, y1) - 2) < 1e-3);
    length += Math.hypot(x2 - x1, y2 - y1);
  }
  assert.ok(Math.abs(length - 4 * Math.PI) < 0.01, String(length));
});

test("draws no line at a pole or where the formula has no value", () => {
  // 1/(x - 0.01) changes its sign, but is never 0.
  assert.deepEqual(sample(["^", ["+", "x", -0.01], -1]), []);
  const ends = sample(["+", "y", ["*", -1, ["ln", "x"]]]);
  assert.ok(ends.length > 0 && ends.every(Number.isFinite));
  for (let index = 0; index < ends.length; index += 2) assert.ok(ends[index]! > 0);
});

test("keeps both lines where they cross", () => {
  const ends = sample(["*", ["+", "x", "y"], ["+", "x", ["*", -1, "y"]]], 101);
  let length = 0;
  for (let index = 0; index < ends.length; index += 4) length += Math.hypot(ends[index + 2]! - ends[index]!, ends[index + 3]! - ends[index + 1]!);
  assert.ok(Math.abs(length - 12 * Math.SQRT2) < 0.1, String(length));
});
