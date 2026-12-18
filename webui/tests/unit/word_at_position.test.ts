import assert from "node:assert/strict";
import { test } from "node:test";

import { findNameAtPosition } from "../../src/docs/word_at_position.ts";

test("finds the name around the caret", () => {
  assert.equal(findNameAtPosition("derive(x^3)", 0), "derive");
  assert.equal(findNameAtPosition("derive(x^3)", 3), "derive");
  assert.equal(findNameAtPosition("derive(x^3)", 6), "derive");
  assert.equal(findNameAtPosition("a = power_mod(4, 13, 497)", 8), "power_mod");
  assert.equal(findNameAtPosition("cos(π)", 4), "π");
});

test("skips numbers and signs", () => {
  assert.equal(findNameAtPosition("1 + 23", 5), null);
  assert.equal(findNameAtPosition("x + y", 2), null);
  assert.equal(findNameAtPosition("2x", 1), "x");
  assert.equal(findNameAtPosition("", 0), null);
});
