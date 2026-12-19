import assert from "node:assert/strict";
import { test } from "node:test";

import type { GeometryItem, GeometryShape } from "../../src/engine/engine_client.ts";
import { clipStraightItem, fitPicture } from "../../src/geometry/view_fitting.ts";

const item = (shape: GeometryShape): GeometryItem => ({ ...shape, group: 0, label: null, text: "", latex: "" });
const line = (a: number, b: number, c: number) => item({ shape: "line", a, b, c });
const square = { x: [0, 10] as [number, number], y: [0, 10] as [number, number] };

test("fits everything that has an end, with a margin", () => {
  const { x, y } = fitPicture([item({ shape: "circle", center: [2, 1], radius: 3 }), item({ shape: "point", at: [9, 0] }), item({ shape: "polygon", points: [[0, 0], [1, 8], [1, 0]] })]);
  assert.ok(x[0] < -1 && x[0] > -3 && x[1] > 9 && x[1] < 11, String(x));
  assert.ok(y[0] < -2 && y[0] > -4 && y[1] > 8 && y[1] < 10, String(y));
});

test("gives a view with a size to one point, lines only, and nothing", () => {
  assert.deepEqual(fitPicture([item({ shape: "point", at: [5, 7] })]), { x: [3, 7], y: [5, 9] });
  assert.deepEqual(fitPicture([]), { x: [-2, 2], y: [-2, 2] });
  // x = 100 and y = 50 cross at [100, 50].
  assert.deepEqual(fitPicture([line(1, 0, -100), line(0, 1, -50)]), { x: [98, 102], y: [48, 52] });
  const parallel = fitPicture([line(0, 1, -3), line(0, 1, 1)]);
  assert.ok(parallel.y[0] < -1 && parallel.y[1] > 3, String(parallel.y));
});

test("shows a line near the points, not a far one", () => {
  const points = [item({ shape: "point", at: [0, 0] }), item({ shape: "point", at: [1, 1] })];
  assert.ok(fitPicture([...points, line(0, 1, 1)]).y[0] < -1);
  assert.ok(fitPicture([...points, line(0, 1, 1000)]).y[0] > -1);
});

test("clips lines, rays and segments to the view", () => {
  const clip = (shape: GeometryItem) => clipStraightItem(shape, square)?.map((point) => point.map((value) => Math.round(value * 1e9) / 1e9 + 0));
  assert.deepEqual(clip(line(1, -1, 0)), [[0, 0], [10, 10]]);
  assert.deepEqual(clip(line(0, 2, -8)), [[10, 4], [0, 4]]);
  assert.equal(clip(line(0, 1, 5)), undefined);
  assert.deepEqual(clip(item({ shape: "ray", from: [5, 5], through: [6, 5] })), [[5, 5], [10, 5]]);
  assert.equal(clip(item({ shape: "ray", from: [-1, 5], through: [-2, 5] })), undefined);
  assert.deepEqual(clip(item({ shape: "segment", from: [-5, 5], to: [5, 5] })), [[0, 5], [5, 5]]);
  assert.equal(clip(line(0, 0, 1)), undefined);
});
