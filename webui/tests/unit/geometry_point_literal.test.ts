import assert from "node:assert/strict";
import { test } from "node:test";

import { chooseDragStep, findPointLiteral, rewritePointLiteral, writeSnappedNumber, type PointMove } from "../../src/geometry/point_literal.ts";

const move = (source: string, name = "a", to: PointMove = { x: "7", y: "-0.5" }) => {
  const literal = findPointLiteral([source], name);
  return literal && rewritePointLiteral(source, literal, to);
};

test("rewrites only the two numbers, at any place in a cell", () => {
  assert.equal(move("a = [0, 0]"), "a = [7, -0.5]");
  assert.equal(move("b = [4, 0]; a=[ 1/2 ,-0.3 ] ; c = [1, 3]"), "b = [4, 0]; a=[ 7 ,-0.5 ] ; c = [1, 3]");
  assert.equal(move("# a = [1, 1]\n  a = [0, 1e-3] # the first\ndraw(a)"), "# a = [1, 1]\n  a = [7, -0.5] # the first\ndraw(a)");
  assert.equal(move('t = "; a = [3, 3]"; a = [\n  0,\n  0\n]'), 't = "; a = [3, 3]"; a = [\n  7,\n  -0.5\n]');
  assert.equal(move("a = [1/3, 1/2]", "a", { x: null, y: "2" }), "a = [1/3, 2]");
});

test("reads the value", () => {
  assert.deepEqual(findPointLiteral(["a = [- 1/4, 2.5e1]"], "a")?.value, [-0.25, 25]);
});

test("takes the last assignment at or above the cell", () => {
  assert.equal(move("a = [0, 0]; a = [1, 1]"), "a = [0, 0]; a = [7, -0.5]");
  assert.equal(findPointLiteral(["a = [0, 0]", "b = [1, 1]", "draw(a, b)"], "a")?.sourceIndex, 0);
  assert.equal(findPointLiteral(["a = [0, 0]", "a = [1, 1]", "draw(a)"], "a")?.sourceIndex, 1);
});

test("rewrites the three numbers of a point of space", () => {
  assert.equal(move("a = [1, 2, 3]", "a", { x: "7", y: "-0.5", z: "0.25" }), "a = [7, -0.5, 0.25]");
  assert.equal(move("a = [1, 2/3, 3]", "a", { x: null, y: null, z: "4" }), "a = [1, 2/3, 4]");
  assert.equal(move("a = [1, 2, 3]"), "a = [7, -0.5, 3]");
  assert.deepEqual(findPointLiteral(["a = [1, -2, 1/2]"], "a")?.value, [1, -2, 0.5]);
});

test("refuses what is not two or three plain numbers", () => {
  for (const source of [
    "a = [u, 0]", "a = [1, 2, 3, 4]", "a = [1, 2, u]", "a = [1, 2] + [1, 0]", "a = midpoint(b, c)", "a == [0, 0]", "# a = [0, 0]", "aa = [0, 0]", "b = [0, 0]",
    "a = [1/0, 0]", "a = [0, 0]; a = 2*a", "a = [0, 0]\nunknown b, a", "a = [0, 0]; a(x) = x", "f(a = [0, 0])", "",
  ]) assert.equal(move(source), null, source);
  assert.equal(findPointLiteral(["a = [0, 0]", "a = 2*a", "draw(a)"], "a"), null);
});

test("snaps to clean steps of at most 5 pixels", () => {
  assert.equal(chooseDragStep(0.01), 0.05);
  assert.equal(chooseDragStep(0.009), 0.02);
  assert.equal(chooseDragStep(0.002), 0.01);
  assert.equal(chooseDragStep(30), 100);
  for (const scale of [1e-9, 3e-5, 0.7, 1, 4e6]) {
    const step = chooseDragStep(scale);
    assert.ok(step <= 5.0001 * scale && step > 1.9 * scale, `${step} for ${scale}`);
  }
});

test("writes short exact decimals", () => {
  assert.equal(writeSnappedNumber(0.30000000000000004, 0.05), "0.3");
  assert.equal(writeSnappedNumber(-0.001, 0.05), "0");
  assert.equal(writeSnappedNumber(1 / 3, 0.02), "0.34");
  assert.equal(writeSnappedNumber(1234, 100), "1200");
  assert.equal(writeSnappedNumber(-2, 0.01), "-2");
  assert.equal(writeSnappedNumber(1.23456e-7, 1e-9), "0.000000123");
});
