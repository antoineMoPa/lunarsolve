// A circuit as SVG: one wire per qubit, one column per step. A click on a column shows the
// state after that step; the first column is the start.

import type { CircuitStep } from "../engine/engine_client.ts";

const SVG = "http://www.w3.org/2000/svg";
const COLUMN_WIDTH = 52;
const ROW_HEIGHT = 40;
const LEFT_MARGIN = 44;
const TOP_MARGIN = 14;
const BOX_SIZE = 28;

function createSvgElement(tag: string, attributes: Record<string, string | number>, text?: string): SVGElement {
  const element = document.createElementNS(SVG, tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, String(value));
  if (text !== undefined) element.textContent = text;
  return element;
}

function findBoxWidth(label: string): number {
  return Math.max(BOX_SIZE, 12 + label.length * 7.3);
}

export class CircuitDiagram {
  readonly element: SVGSVGElement;
  private readonly highlights: SVGElement[] = [];
  /** Where each column starts, and its width: the start, then one per step. Long labels widen theirs. */
  private readonly columns: { left: number; width: number }[] = [];

  constructor(qubitCount: number, steps: CircuitStep[], private readonly selectState: (index: number) => void) {
    let left = LEFT_MARGIN;
    for (const label of ["", ...steps.map((step) => step.label)]) {
      const width = Math.max(COLUMN_WIDTH, findBoxWidth(label) + 14);
      this.columns.push({ left, width });
      left += width;
    }
    const width = left + 10;
    const height = TOP_MARGIN * 2 + qubitCount * ROW_HEIGHT - (ROW_HEIGHT - BOX_SIZE);
    this.element = createSvgElement("svg", { class: "circuit-diagram", width, height, viewBox: `0 0 ${width} ${height}`, role: "group", "aria-label": "Circuit. Pick a column to see the state after it" }) as SVGSVGElement;
    for (let column = 0; column <= steps.length; column++) this.addColumnHighlight(column, height);
    for (let qubit = 1; qubit <= qubitCount; qubit++) {
      const y = this.findWireY(qubit);
      this.element.append(
        createSvgElement("text", { x: 6, y, class: "circuit-qubit" }, `q${qubit}`),
        createSvgElement("line", { x1: LEFT_MARGIN - 6, x2: width - 6, y1: y, y2: y, class: "circuit-wire" }));
    }
    this.element.append(createSvgElement("text", { x: this.findColumnX(0), y: height - 2, class: "circuit-start" }, "start"));
    steps.forEach((step, index) => this.drawStep(step, this.findColumnX(index + 1)));
  }

  highlightColumn(index: number): void {
    this.highlights.forEach((highlight, column) => highlight.classList.toggle("selected", column === index));
  }

  private findWireY(qubit: number): number {
    return TOP_MARGIN + BOX_SIZE / 2 + (qubit - 1) * ROW_HEIGHT;
  }

  private findColumnX(column: number): number {
    const found = this.columns[column];
    return found ? found.left + found.width / 2 : LEFT_MARGIN;
  }

  private addColumnHighlight(column: number, height: number): void {
    const highlight = createSvgElement("rect", {
      x: (this.columns[column]?.left ?? 0) + 2, y: 2, width: (this.columns[column]?.width ?? COLUMN_WIDTH) - 4, height: height - 4, rx: 6,
      class: "circuit-column", tabindex: 0, role: "button",
      "aria-label": column === 0 ? "Show the start state" : `Show the state after step ${column}`,
    });
    highlight.addEventListener("click", () => this.selectState(column));
    highlight.addEventListener("keydown", (event) => {
      if ((event as KeyboardEvent).key === "Enter" || (event as KeyboardEvent).key === " ") this.selectState(column);
    });
    this.highlights.push(highlight);
    this.element.append(highlight);
  }

  private drawStep(step: CircuitStep, x: number): void {
    const controls = step.qubits.slice(0, step.controls);
    const targets = step.qubits.slice(step.controls);
    const ys = step.qubits.map((qubit) => this.findWireY(qubit));
    const group = createSvgElement("g", { class: "circuit-step" });
    group.append(createSvgElement("title", {}, `${step.controls > 0 ? "controlled " : ""}${step.label} on ${step.qubits.join(", ")}`));
    if (step.qubits.length > 1) {
      group.append(createSvgElement("line", { x1: x, x2: x, y1: Math.min(...ys), y2: Math.max(...ys), class: "circuit-link" }));
    }
    for (const qubit of controls) group.append(createSvgElement("circle", { cx: x, cy: this.findWireY(qubit), r: 4.5, class: "circuit-control" }));
    const targetYs = targets.map((qubit) => this.findWireY(qubit));
    if (step.label === "SWAP" && targets.length === 2) {
      for (const y of targetYs) group.append(this.drawCross(x, y));
    } else if (step.label === "X" && controls.length > 0 && targets.length === 1) {
      const y = targetYs[0] ?? 0;
      group.append(createSvgElement("circle", { cx: x, cy: y, r: 10, class: "circuit-target" }),
        createSvgElement("line", { x1: x - 10, x2: x + 10, y1: y, y2: y, class: "circuit-target-line" }),
        createSvgElement("line", { x1: x, x2: x, y1: y - 10, y2: y + 10, class: "circuit-target-line" }));
    } else {
      const top = Math.min(...targetYs) - BOX_SIZE / 2;
      const boxHeight = Math.max(...targetYs) - Math.min(...targetYs) + BOX_SIZE;
      const boxWidth = findBoxWidth(step.label);
      group.append(
        createSvgElement("rect", { x: x - boxWidth / 2, y: top, width: boxWidth, height: boxHeight, rx: 4, class: "circuit-box" }),
        createSvgElement("text", { x, y: top + boxHeight / 2, class: "circuit-label" }, step.label));
    }
    this.element.append(group);
  }

  private drawCross(x: number, y: number): SVGElement {
    const cross = createSvgElement("g", {});
    cross.append(createSvgElement("line", { x1: x - 6, x2: x + 6, y1: y - 6, y2: y + 6, class: "circuit-target-line" }),
      createSvgElement("line", { x1: x - 6, x2: x + 6, y1: y + 6, y2: y - 6, class: "circuit-target-line" }));
    return cross;
  }
}
