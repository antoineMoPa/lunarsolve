// Draws the text of a text cell.

import { renderFormulaInto } from "../formulas/formula_view.ts";
import { createElement } from "../shared/dom_helpers.ts";
import { parseRichText, type Block, type Inline } from "./rich_text.ts";

export function renderRichTextInto(element: HTMLElement, text: string): void {
  element.replaceChildren(...parseRichText(text).map(createBlock));
}

function createBlock(block: Block): HTMLElement {
  if (block.kind === "formula") {
    const formula = createElement("div", { class: "text-formula" });
    renderLatexInto(formula, block.latex, `$$${block.latex}$$`, true);
    return formula;
  }
  if (block.kind === "list") {
    const items = block.items.map((parts) => createElement("li", {}, ...parts.map(createInline)));
    return block.start === null ? createElement("ul", {}, ...items) : createElement("ol", { start: String(block.start) }, ...items);
  }
  const parts = block.parts.map(createInline);
  if (block.kind === "paragraph") return createElement("p", {}, ...parts);
  return createElement(block.level === 1 ? "h1" : block.level === 2 ? "h2" : "h3", {}, ...parts);
}

function createInline(part: Inline): Node {
  if (part.kind === "text") return document.createTextNode(part.text);
  if (part.kind === "code") return createElement("code", {}, part.text);
  if (part.kind === "formula") {
    const formula = createElement("span");
    renderLatexInto(formula, part.text, `$${part.text}$`, false);
    return formula;
  }
  const children = part.parts.map(createInline);
  if (part.kind === "link") return createElement("a", { href: part.url, target: "_blank", rel: "noopener" }, ...children);
  return createElement(part.kind === "bold" ? "strong" : "em", {}, ...children);
}

/** A formula that KaTeX cannot read stays as the person wrote it, in red. */
function renderLatexInto(element: HTMLElement, latex: string, written: string, displayMode: boolean): void {
  renderFormulaInto(element, { latex, text: written }, displayMode);
  if (element.querySelector(".katex")) return;
  element.classList.add("text-formula-error");
  element.title = "KaTeX cannot read this formula";
}
