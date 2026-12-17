import katex from "katex";

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { FormulaText } from "../engine/engine_client.ts";

/** Writes the plain text instead if KaTeX cannot read the formula. */
export function renderFormulaInto(element: HTMLElement, formula: FormulaText, displayMode: boolean): void {
  try {
    katex.render(formula.latex, element, { displayMode, throwOnError: true, strict: "ignore", maxExpand: 10000 });
  } catch {
    element.textContent = formula.text;
  }
}

/** A plain integer or decimal has nothing to approximate. */
export function isAlreadyDecimal(text: string): boolean {
  return /^-?\d+(\.\d+)?$/.test(text) || /\d\.\d/.test(text);
}

/** `approximate` runs a new cell from the source it receives. */
export function createFormulaView(formula: FormulaText, approximate?: (source: string) => void): HTMLElement {
  const body = createElement("div", { class: "formula-body" });
  renderFormulaInto(body, formula, true);
  const copy = createButton("copy", "formula-copy", () => {
    void navigator.clipboard.writeText(formula.text).then(() => {
      copy.textContent = "copied";
      setTimeout(() => (copy.textContent = "copy"), 1200);
    });
  }, "Copy as code");
  const approx = approximate && !isAlreadyDecimal(formula.text)
    ? createButton("≈", "formula-copy formula-approx", () => approximate(`approx(${formula.text})`), "Approximate with decimals")
    : null;
  return createElement("div", { class: "formula" }, body, approx, copy);
}
