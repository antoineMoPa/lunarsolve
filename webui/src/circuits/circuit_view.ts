// What schematic(...) and scope(...) show: the circuit alone, or the circuit with its scope beside or under it.

import { createElement } from "../shared/dom_helpers.ts";
import type { SchematicDescription, ScopeDescription } from "../engine/engine_client.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { createSchematicView } from "./schematic_view.ts";
import { ScopeView } from "./scope_view.ts";

function describeSchematic(schematic: SchematicDescription): string {
  const count = schematic.parts.length;
  const probes = schematic.probes.length;
  return `circuit · ${count} part${count === 1 ? "" : "s"}${probes > 0 ? ` · ${probes} probe${probes === 1 ? "" : "s"}` : ""}`;
}

export function createCircuitView(output: SchematicDescription | ScopeDescription): PlotView {
  if (output.kind === "schematic") {
    const head = createElement("div", { class: "plot-head" }, createElement("span", { class: "plot-item" }, describeSchematic(output)));
    const element = createElement("div", { class: "plot circuit" }, head, createElement("div", { class: "circuit-body" }, createSchematicView(output)));
    return { element, stopPlot: () => undefined, freezePlot: () => undefined };
  }
  const scope = new ScopeView(output);
  const element = createElement("div", { class: "plot circuit" });
  if (output.schematic) {
    element.classList.add("with-schematic");
    element.append(createElement("div", { class: "circuit-body" }, createSchematicView(output.schematic)));
  }
  element.append(scope.element);
  return { element, stopPlot: () => scope.stopScope(), freezePlot: () => undefined };
}
