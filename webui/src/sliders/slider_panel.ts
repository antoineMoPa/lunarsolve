import { createElement } from "../shared/dom_helpers.ts";
import { listSliderLiterals, writeSliderValue, type SliderLiteral } from "./slider_literal.ts";

/** The sliders of a cell, under its source. */
export class SliderPanel {
  readonly element = createElement("div", { class: "sliders", hidden: "" });
  private shape = "";
  private rows: { input: HTMLInputElement; readout: HTMLElement }[] = [];

  constructor(private readonly moveSlider: (name: string, value: string) => void) {}

  /** Keeps the elements when only values changed: the person may hold one of them. */
  showSource(source: string): void {
    const literals = listSliderLiterals(source);
    const shape = JSON.stringify(literals.map(({ name, start, end, step }) => [name, start, end, step]));
    if (shape !== this.shape) {
      this.shape = shape;
      this.element.replaceChildren();
      this.rows = literals.map((literal) => this.createRow(literal));
      this.element.hidden = literals.length === 0;
    }
    literals.forEach((literal, index) => {
      const row = this.rows[index];
      if (!row) return;
      const text = writeSliderValue(literal.value, literal);
      if (document.activeElement !== row.input || Number(row.input.value) !== literal.value) row.input.value = text;
      row.readout.textContent = text;
    });
  }

  private createRow(literal: SliderLiteral): { input: HTMLInputElement; readout: HTMLElement } {
    const input = createElement("input", {
      type: "range", min: String(literal.start), max: String(literal.end), step: String(literal.step), "aria-label": literal.name,
    });
    const readout = createElement("span", { class: "slider-value" });
    input.addEventListener("input", () => {
      const text = writeSliderValue(Number(input.value), literal);
      readout.textContent = text;
      this.moveSlider(literal.name, text);
    });
    this.element.append(createElement("label", { class: "slider-row" }, createElement("span", { class: "slider-name" }, literal.name), input, readout));
    return { input, readout };
  }
}
