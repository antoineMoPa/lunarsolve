// What bloch(state), show_state(state) and circuit(...) show: Bloch spheres, probability bars,
// and for a circuit its diagram, where a click picks the step to look at.

import { createElement } from "../shared/dom_helpers.ts";
import type { QuantumDescription, QuantumState } from "../engine/engine_client.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { AnimationPlayer } from "../plots/animation_player.ts";
import { BlochSphere } from "./bloch_sphere.ts";
import { CircuitDiagram } from "./circuit_diagram.ts";
import { StateBars } from "./state_bars.ts";

/** Above this many qubits, a circuit shows bars but no spheres. */
const MAXIMUM_SPHERES = 4;

function describeHead(quantum: QuantumDescription): string {
  const qubits = `${quantum.qubits} qubit${quantum.qubits === 1 ? "" : "s"}`;
  if (quantum.view === "circuit") return `circuit · ${qubits} · ${quantum.steps.length} steps`;
  return `${quantum.view === "bloch" ? "Bloch spheres" : "state"} · ${qubits}`;
}

export function createQuantumView(quantum: QuantumDescription): PlotView {
  const showsSpheres = quantum.view === "bloch" || (quantum.view === "circuit" && quantum.qubits <= MAXIMUM_SPHERES);
  const showsBars = quantum.view !== "bloch";
  const spheres = showsSpheres ? Array.from({ length: quantum.qubits }, (_, index) => new BlochSphere(index + 1)) : [];
  const bars = showsBars ? new StateBars(quantum.qubits) : null;
  const stepNote = createElement("div", { class: "circuit-note" });

  const showState = (state: QuantumState | undefined): void => {
    if (!state) return;
    spheres.forEach((sphere, index) => {
      const vector = state.bloch[index];
      if (vector) sphere.showVector(vector);
    });
    bars?.showState(state);
  };

  const head = createElement("div", { class: "plot-head" }, createElement("span", { class: "plot-item" }, describeHead(quantum)));
  const body = createElement("div", { class: "quantum-body" });
  const element = createElement("div", { class: "plot quantum" }, head);

  let player: AnimationPlayer | null = null;
  if (quantum.view === "circuit") {
    const lastIndex = quantum.states.length - 1;
    const selectState = (index: number): void => {
      diagram.highlightColumn(index);
      stepNote.textContent = index === 0 ? "The start." : index === lastIndex ? `After every step. Pick a column to go back.` : `After step ${index} of ${lastIndex}.`;
      showState(quantum.states[index]);
    };
    const diagram = new CircuitDiagram(quantum.qubits, quantum.steps, selectState);
    element.append(createElement("div", { class: "circuit-scroll" }, diagram.element), stepNote);
    selectState(lastIndex);
  } else if (quantum.time) {
    const frames = quantum.states;
    spheres.forEach((sphere, index) => sphere.showTrail(frames.map((frame) => frame.bloch[index] ?? [0, 0, 0])));
    const [start, end] = quantum.time;
    player = new AnimationPlayer(quantum.time, (time) => {
      const frame = Math.round(((time - start) / (end - start)) * frames.length) % frames.length;
      showState(frames[frame]);
    });
    showState(frames[0]);
  } else {
    showState(quantum.states[0]);
  }

  if (spheres.length > 0) body.append(createElement("div", { class: "bloch-row" }, ...spheres.map((sphere) => sphere.element)));
  if (bars) body.append(bars.element);
  element.append(body);
  if (player) element.append(player.element);
  return {
    element,
    stopPlot: () => player?.stopPlayer(),
    freezePlot: () => player?.stopPlayer(),
  };
}
