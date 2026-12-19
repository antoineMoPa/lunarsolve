import { createElement } from "../shared/dom_helpers.ts";

/** The values under the pointer, next to it. */
export class PlotTooltip {
  readonly element = createElement("div", { class: "plot-tooltip", hidden: "" });

  hideTooltip(): void {
    this.element.hidden = true;
  }

  showRows(rows: HTMLElement[], x: number, y: number, width: number, height: number): void {
    this.element.hidden = false;
    this.element.replaceChildren(...rows);
    const { offsetWidth, offsetHeight } = this.element;
    const left = x + 14 + offsetWidth > width ? x - 14 - offsetWidth : x + 14;
    const top = Math.min(Math.max(6, y - offsetHeight - 10), height - offsetHeight - 6);
    this.element.style.transform = `translate(${Math.max(4, left)}px, ${top}px)`;
  }
}

export function createReadingRow(color: string | null, name: string, value: string): HTMLElement {
  const shortName = name.length > 40 ? `${name.slice(0, 39)}…` : name;
  return createElement("div", { class: "plot-tooltip-row" },
    color && createElement("span", { class: "plot-key", style: `--key-color: ${color}` }),
    createElement("strong", {}, value),
    createElement("span", { class: "plot-tooltip-name" }, shortName));
}
