import assert from "node:assert/strict";
import { test } from "node:test";

import { parseInline, parseRichText } from "../../src/text/rich_text.ts";
import { isTextSource, readTextSource, writeTextSource } from "../../src/text/text_source.ts";

test("keeps a text in comments, and reads it back", () => {
  const text = "# Title\n\nThe area is $\\pi r^2$\n- one";
  const source = writeTextSource(text);
  assert.equal(source, "# # Title\n#\n# The area is $\\pi r^2$\n# - one");
  assert.equal(readTextSource(source), text);
  assert.ok(isTextSource(source));
  assert.equal(writeTextSource(" \n"), "");
});

test("tells text from code", () => {
  assert.ok(isTextSource("#no space"));
  assert.ok(!isTextSource("# a comment\n1 + 1"));
  assert.ok(!isTextSource("1 + 1 # a comment"));
  assert.ok(!isTextSource(""));
});

test("reads formulas, and leaves prices alone", () => {
  assert.deepEqual(parseInline("so $x^2$, ok"), [
    { kind: "text", text: "so " }, { kind: "formula", text: "x^2" }, { kind: "text", text: ", ok" }]);
  for (const text of ["from $5 to $6", "a $ b $ c", "only $x"]) assert.deepEqual(parseInline(text), [{ kind: "text", text }]);
  assert.deepEqual(parseInline("\\$x$"), [{ kind: "text", text: "$x$" }]);
  // Markdown signs inside a formula belong to it.
  assert.deepEqual(parseInline("$a*b*c$"), [{ kind: "formula", text: "a*b*c" }]);
});

test("reads bold, italic, code and web links only", () => {
  assert.deepEqual(parseInline("**a $b$**"), [{ kind: "bold", parts: [{ kind: "text", text: "a " }, { kind: "formula", text: "b" }] }]);
  assert.deepEqual(parseInline("*a*`b*c*`"), [{ kind: "italic", parts: [{ kind: "text", text: "a" }] }, { kind: "code", text: "b*c*" }]);
  assert.deepEqual(parseInline("[a](https://b.c)"), [{ kind: "link", url: "https://b.c", parts: [{ kind: "text", text: "a" }] }]);
  assert.equal(parseInline("[a](javascript:alert(1))")[0]!.kind, "text");
  assert.deepEqual(parseInline("2 * 3 * 4"), [{ kind: "text", text: "2 * 3 * 4" }]);
});

test("reads blocks", () => {
  const blocks = parseRichText("## Title\ntext\nmore\n- a\n- b\n\n3. c\n$$\nx\n= 1\n$$\n$$y$$");
  assert.deepEqual(blocks.map((block) => block.kind), ["heading", "paragraph", "list", "list", "formula", "formula"]);
  assert.deepEqual(blocks[4], { kind: "formula", latex: "x\n= 1" });
  assert.deepEqual(parseRichText("$$ x").map((block) => block.kind), ["paragraph"]);
});
