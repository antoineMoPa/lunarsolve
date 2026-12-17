import assert from "node:assert/strict";
import { test } from "node:test";

import { formatReading, listTicks } from "../../src/plots/axis_ticks.ts";

const listLabels = (start: number, end: number, count: number) => listTicks([start, end], count).map((tick) => tick.label);

test("picks round steps", () => {
  assert.deepEqual(listLabels(-10, 10, 4), ["−10", "−5", "0", "5", "10"]);
  assert.deepEqual(listLabels(0, 1, 5), ["0", "0.2", "0.4", "0.6", "0.8", "1.0"]);
  assert.deepEqual(listLabels(0.11, 0.14, 4), ["0.11", "0.12", "0.13", "0.14"]);
});

test("writes huge and tiny steps with exponents", () => {
  assert.deepEqual(listLabels(0, 3e7, 3), ["0", "1e7", "2e7", "3e7"]);
  assert.equal(listLabels(1e-6, 4e-6, 3)[0], "1e−6");
});

test("keeps readings short", () => {
  assert.equal(formatReading(Math.PI), "3.1416");
  assert.equal(formatReading(-2e-9), "−2.000e−9");
  assert.equal(formatReading(Infinity), "undefined");
});
