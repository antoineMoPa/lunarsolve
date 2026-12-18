// The probability of each basis state as a bar. The color is the phase of its amplitude:
// red for +1, cyan for -1, the colors of the wheel in between.

import { createElement } from "../shared/dom_helpers.ts";
import type { QuantumState } from "../engine/engine_client.ts";

/** Above this many basis states, the bars have no labels under them. */
const MAXIMUM_LABELLED_BARS = 32;

export function findPhaseColor(real: number, imaginary: number): string {
  const degrees = ((Math.atan2(imaginary, real) * 180) / Math.PI + 360) % 360;
  return `hsl(${degrees.toFixed(0)} 78% 60%)`;
}

export function writeBasisLabel(index: number, qubitCount: number): string {
  return `|${index.toString(2).padStart(qubitCount, "0")}⟩`;
}

function writeAmplitude(real: number, imaginary: number): string {
  const sign = imaginary < 0 ? "−" : "+";
  return `${real.toFixed(3)} ${sign} ${Math.abs(imaginary).toFixed(3)}i`;
}

export class StateBars {
  readonly element: HTMLElement;
  private readonly bars: { bar: HTMLElement; column: HTMLElement; percent: HTMLElement }[];

  constructor(private readonly qubitCount: number) {
    const count = 2 ** qubitCount;
    const hasLabels = count <= MAXIMUM_LABELLED_BARS;
    this.bars = Array.from({ length: count }, (_, index) => {
      const bar = createElement("div", { class: "state-bar" });
      const percent = createElement("div", { class: "state-percent" });
      const column = createElement("div", { class: "state-column" },
        createElement("div", { class: "state-track" }, hasLabels ? percent : null, bar),
        hasLabels ? createElement("div", { class: "state-label" }, writeBasisLabel(index, qubitCount)) : null);
      return { bar, column, percent };
    });
    const legend = createElement("div", { class: "state-legend" },
      createElement("span", { class: "phase-wheel", "aria-hidden": "true" }), "color: phase · height: probability, the tallest bar full");
    this.element = createElement("div", { class: "state-bars" },
      createElement("div", { class: "state-columns", role: "list" }, ...this.bars.map(({ column }) => column)), legend);
  }

  showState(state: QuantumState): void {
    const chances = state.amplitudes.map(([real, imaginary]) => real * real + imaginary * imaginary);
    const total = chances.reduce((sum, chance) => sum + chance, 0) || 1;
    const tallest = Math.max(...chances) || 1;
    state.amplitudes.forEach(([real, imaginary], index) => {
      const entry = this.bars[index];
      if (!entry) return;
      const chance = (chances[index] ?? 0) / total;
      entry.bar.style.height = `${(((chances[index] ?? 0) / tallest) * 85).toFixed(2)}%`;
      entry.column.dataset.chance = chance.toFixed(4);
      entry.percent.textContent = chance < 0.0005 ? "" : `${(chance * 100).toFixed(chance < 0.1 ? 1 : 0)}%`;
      entry.bar.style.background = findPhaseColor(real, imaginary);
      const text = `${writeBasisLabel(index, this.qubitCount)}  ${(chance * 100).toFixed(1)}%  amplitude ${writeAmplitude(real, imaginary)}`;
      entry.column.title = text;
      entry.column.setAttribute("aria-label", text);
      entry.column.setAttribute("role", "listitem");
    });
  }
}
