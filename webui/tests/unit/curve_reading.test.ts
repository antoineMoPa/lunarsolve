import assert from "node:assert/strict";
import { test } from "node:test";

import { readCurveValue } from "../../src/plots/curve_reading.ts";

const line = new Float64Array([0, 0, 1, 10, 2, NaN, 3, 30]);

test("reads between points", () => {
  assert.equal(readCurveValue(line, 0.5), 5);
  assert.equal(readCurveValue(line, 1), 10);
  // Next to a gap, the point itself still has its value.
  assert.equal(readCurveValue(line, 3), 30);
});

test("returns NaN in gaps and outside the curve", () => {
  assert.ok(Number.isNaN(readCurveValue(line, 1.5)));
  assert.ok(Number.isNaN(readCurveValue(line, -1)));
  assert.ok(Number.isNaN(readCurveValue(line, 4)));
  assert.ok(Number.isNaN(readCurveValue(new Float64Array(), 0)));
});
