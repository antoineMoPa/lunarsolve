import assert from "node:assert/strict";
import { test } from "node:test";

import { callsFunction, slugifyName, slugifyTitle, splitIntoStatements, toCellSource, type WasmEngine } from "../../scripts/docs_site/site_sources.ts";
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

test("splits code into one cell per result, and keeps quiet lines with the next one", () => {
  // Stands in for the engine: an empty line ends a cell, except inside a function.
  const engine = { split_into_cells: (source: string) => JSON.stringify({ cells: source.split(/\n\s*\n(?!  |end)/) }) } as unknown as WasmEngine;
  assert.deepEqual(splitIntoStatements(engine, [
    "unknown x", "p = x + 1   # a name", "p^2         # squared", "            # and more", "p == 2", "a = [0, 0]; b = [1, 1]", "f(n) = n^2",
    "function g(n)", "  return n", "end", "g(3)", "k = 1; k + 1", "last = 5",
  ].join("\n")), [
    "unknown x\np = x + 1   # a name\np^2         # squared\n            # and more", "p == 2",
    "a = [0, 0]; b = [1, 1]\nf(n) = n^2\nfunction g(n)\n  return n\nend\ng(3)", "k = 1; k + 1", "last = 5",
  ]);
});

test("every sample has a summary and a page of its own", () => {
  const paths = SAMPLES.map((sample) => `${slugifyTitle(sample.group)}/${slugifyTitle(sample.title)}`);
  assert.equal(new Set(paths).size, paths.length, "two samples of a group have the same slug");
  const missing = SAMPLES.filter((sample) => !sample.summary?.trim()).map((sample) => sample.title);
  assert.deepEqual(missing, []);
});
