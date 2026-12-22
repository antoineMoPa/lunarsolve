import assert from "node:assert/strict";
import { test } from "node:test";
import { convertPastedTable } from "../../src/tables/pasted_table.ts";

const TABLE_HTML = "<html><table><tr><td>1</td></tr></table></html>";

test("turns spreadsheet cells into a list of rows", () => {
  assert.equal(convertPastedTable("year\tsales\r\n2024\t1,200.50\r\n2025\t\r\n", ""), '[["year", "sales"],\n [2024, 1200.50],\n [2025, nothing]]');
  assert.equal(convertPastedTable("1\t2\t3", ""), "[1, 2, 3]");
  assert.equal(convertPastedTable("\t2\n1\t3", TABLE_HTML), "[[nothing, 2],\n [1, 3]]");
});

test("reads the numbers that spreadsheets print", () => {
  assert.equal(convertPastedTable("$1,200\t-€3.5\t12%\t(300)\t.5\t2E+03\t-1", ""), "[1200, -3.5, 12/100, -300, 0.5, 2E+03, -1]");
  assert.equal(convertPastedTable("1,2\t2024-01-02\te5\t-\t1.2.3\t12a", ""), '["1,2", "2024-01-02", "e5", "-", "1.2.3", "12a"]');
});

test("keeps cells in quotes whole", () => {
  assert.equal(convertPastedTable('"a\nb"\t"say ""hi"""\n1\t2', ""), "[[\"a b\", \"say 'hi'\"],\n [1, 2]]");
});

test("turns one column of a spreadsheet into a flat list", () => {
  assert.equal(convertPastedTable("sales\n10\n\n30\n", TABLE_HTML), "[10, nothing, 30]");
  assert.equal(convertPastedTable("10\n20", ""), null);
  assert.equal(convertPastedTable("x = 1\ny = 2", TABLE_HTML), null);
});

test("leaves code and other texts alone", () => {
  assert.equal(convertPastedTable("x + 1", ""), null);
  assert.equal(convertPastedTable("\tx = 1\n\ty = 2", ""), null);
  assert.equal(convertPastedTable("for k in 1..3\n\tprint(k)\nend", ""), null);
  assert.equal(convertPastedTable("", ""), null);
});
