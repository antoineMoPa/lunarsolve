import assert from "node:assert/strict";
import { test } from "node:test";

import { decodeSheetHash, encodeSheetHash, isSheetHash } from "../../src/notebook/sheet_link.ts";

test("gives the same cells back, with any text", () => {
  const cells = ["unknown x", "function f(n)\n  return n^2\nend", "cos(π) # ≈ é 🌙 ???>>>~~~", ""];
  const hash = encodeSheetHash(cells);
  assert.match(hash, /^#sheet=[A-Za-z0-9_-]+$/);
  assert.ok(isSheetHash(hash));
  assert.deepEqual(decodeSheetHash(hash), cells);
});

test("holds a long notebook", () => {
  const cells = Array.from({ length: 5000 }, (_, index) => `a${index} = ${index} # é`);
  assert.deepEqual(decodeSheetHash(encodeSheetHash(cells)), cells);
});

test("refuses damaged links", () => {
  const hash = encodeSheetHash(["1 + 1", "2 + 2"]);
  assert.equal(decodeSheetHash(hash.slice(0, -5)), null);
  assert.equal(decodeSheetHash("#sheet="), null);
  assert.equal(decodeSheetHash("#sheet=%%%"), null);
  assert.equal(decodeSheetHash(`#sheet=${btoa("null")}`), null);
  assert.equal(decodeSheetHash(`#sheet=${btoa('{"cells":[1]}')}`), null);
  assert.ok(!isSheetHash("#other"));
});
