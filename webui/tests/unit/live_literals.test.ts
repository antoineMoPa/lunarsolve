import assert from "node:assert/strict";
import { test } from "node:test";
import { findMapLiteral, paintMapCell, rewriteMapLiteral, rewritePoints } from "../../src/search/map_literal.ts";
import { listSliderLiterals, rewriteSliderValue, writeSliderValue } from "../../src/sliders/slider_literal.ts";

test("reads the sliders of a cell", () => {
  const found = listSliderLiterals("a = slider(1/4, 0, 1); b=slider( -3 , -10, 10, 0.5 ) # c = slider(1, 0, 2)\nd = 2*slider(1, 0, 2)");
  assert.deepEqual(found.map(({ name, value, start, end, step }) => [name, value, start, end, step]), [["a", 0.25, 0, 1, 0.01], ["b", -3, -10, 10, 0.5]]);
});

test("rewrites only the value of a slider", () => {
  assert.equal(rewriteSliderValue("x = 1\nb = slider( -3 , -10, 10) # -3", "b", "7.5"), "x = 1\nb = slider( 7.5 , -10, 10) # -3");
  assert.equal(rewriteSliderValue("b = 3", "b", "7"), null);
});

test("writes short decimals", () => {
  const [slider] = listSliderLiterals("a = slider(0, 0, 1, 0.1)");
  assert.equal(writeSliderValue(0.1 + 0.2, slider!), "0.3");
});

test("finds and rewrites the rows of a map, the last place first", () => {
  const sources = ['m = ["S.", ".G"]', 'n = ["no", "S.", ".G"]\nexplore(n)', "explore(m)"];
  const literal = findMapLiteral(sources, ["S.", ".G"]);
  assert.equal(literal?.sourceIndex, 1);
  assert.equal(rewriteMapLiteral(sources[1]!, literal!, ["S#", "#G"]), 'n = ["no", "S#", "#G"]\nexplore(n)');
  assert.equal(findMapLiteral(sources, ["S.", "G."]), null);
});

test("paints walls, and moves S without covering G", () => {
  const rows = ["S.", ".G"];
  assert.deepEqual(paintMapCell(rows, 0, 1, "#"), ["S#", ".G"]);
  assert.deepEqual(paintMapCell(rows, 1, 0, "S"), ["..", "SG"]);
  assert.equal(paintMapCell(rows, 1, 1, "S"), rows);
});

test("moves every point at a place, and nothing in comments and texts", () => {
  const source = 'a = [5, 3] # [5, 3]\npolygon(a, [ 5 , 3.0 ], [5, 4], [[5, 3], "[5, 3]"])';
  assert.equal(rewritePoints(source, [5, 3], [6, 1]), 'a = [6, 1] # [5, 3]\npolygon(a, [6, 1], [5, 4], [[6, 1], "[5, 3]"])');
  assert.equal(rewritePoints(source, [9, 9], [1, 1]), null);
});
