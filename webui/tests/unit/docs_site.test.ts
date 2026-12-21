import assert from "node:assert/strict";
import { test } from "node:test";

import { callsFunction, slugifyName, slugifyTitle, toCellSource } from "../../scripts/docs_site/site_sources.ts";
import { SAMPLES } from "../../src/samples/sample_list.ts";

test("turns titles into slugs", () => {
  assert.equal(slugifyTitle("Toss 20 coins, 2000 times"), "toss-20-coins-2000-times");
  assert.equal(slugifyTitle("Karnaugh map (Quine-McCluskey)"), "karnaugh-map-quine-mccluskey");
  assert.equal(slugifyTitle("Électron: 3d"), "electron-3d");
});

test("keeps names, and writes signs as code points", () => {
  assert.equal(slugifyName("is_prime"), "is_prime");
  assert.equal(slugifyName("π"), "u3c0");
});

test("finds calls, not words in comments or longer names", () => {
  assert.ok(callsFunction("unknown x\nintegrate(x^2)", "integrate"));
  assert.ok(callsFunction("y = sum (k, k, 1, n)", "sum"));
  assert.ok(!callsFunction("# integrate(x) later\nderive(x)", "integrate"));
  assert.ok(!callsFunction("cumsum([1, 2])", "sum"));
  assert.ok(!callsFunction("my.sum(1)", "sum"));
});

test("splits a Docs example into lines", () => {
  assert.equal(toCellSource("unknown x; expand((x + 1)^3)"), "unknown x\nexpand((x + 1)^3)");
});

test("every sample has a summary and a page of its own", () => {
  const paths = SAMPLES.map((sample) => `${slugifyTitle(sample.group)}/${slugifyTitle(sample.title)}`);
  assert.equal(new Set(paths).size, paths.length, "two samples of a group have the same slug");
  const missing = SAMPLES.filter((sample) => !sample.summary?.trim()).map((sample) => sample.title);
  assert.deepEqual(missing, []);
});
