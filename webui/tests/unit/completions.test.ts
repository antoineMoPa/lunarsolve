import assert from "node:assert/strict";
import { test } from "node:test";

import type { SymbolDoc } from "../../src/engine/engine_client.ts";
import { completeWord, findCompletions, findWordBefore } from "../../src/phone/completions.ts";

const createDoc = (name: string, signature: string, group = "Algebra"): SymbolDoc =>
  ({ name, signature, group, summary: "", parameters: [], example: "" });
const docs = [createDoc("solve_system", "solve_system(equations)"), createDoc("solve", "solve(equation)"),
  createDoc("pi", "pi"), createDoc("solve_secret", "solve_secret(x)", "Internal")];

test("finds the word before the caret", () => {
  assert.equal(findWordBefore("1 + sol", 7), "sol");
  assert.equal(findWordBefore("2sin", 4), "sin");
  assert.equal(findWordBefore("sin(", 4), "");
  assert.equal(findWordBefore("12", 2), "");
  assert.equal(findWordBefore("solve", 3), "sol");
});

test("suggests the names that start like the word, without the internal ones", () => {
  assert.deepEqual(findCompletions(docs, "sol").map((doc) => doc.name), ["solve", "solve_system"]);
  assert.deepEqual(findCompletions(docs, ""), []);
});

test("opens the parenthesis of a function only", () => {
  assert.equal(completeWord(docs[1]!), "solve(");
  assert.equal(completeWord(docs[2]!), "pi");
});
