// Draws one output of a cell: a formula, a text, a picture, a plot. The notebook and the docs pages use the
// same views, so a change to a view shows in both.

import { createElement } from "../shared/dom_helpers.ts";
import type { EngineSession, Output, PlanePoint, SpaceItem } from "../engine/engine_client.ts";
import { createFormulaView } from "../formulas/formula_view.ts";
import { BarView } from "../plots/bar_view.ts";
import { createPlotView, type PlotView } from "../plots/plot_view.ts";
import { describeShapePlot } from "../plots/space_shapes.ts";
import { createBitplotView } from "../automata/bitplot_view.ts";
import { createLifeView } from "../automata/life_view.ts";
import { createQuantumView } from "../quantum/quantum_view.ts";
import { createCircuitView } from "../circuits/circuit_view.ts";
import { createGeometryView, type GeometryView } from "../geometry/geometry_view.ts";
import type { PointMove } from "../geometry/point_literal.ts";
import { SearchView } from "../search/search_view.ts";
import { createImageView, createSoundView } from "./media_view.ts";

/** What the person can do on an output. A page that only shows outputs uses READ_ONLY_OUTPUT_ACTIONS. */
export interface OutputActions {
  /** A click on a formula: the notebook adds it as a new cell. */
  useFormula(source: string): void;
  /** at has 2 numbers, or 3 for a point of space. */
  canMovePoint(name: string, at: readonly number[]): boolean;
  movePoint(name: string, move: PointMove): Promise<void>;
  canEditMap(rows: string[]): boolean;
  editMap(from: string[], to: string[]): void;
  canMoveMapPoint(point: PlanePoint): boolean;
  moveMapPoint(from: PlanePoint, to: PlanePoint): void;
}

export const READ_ONLY_OUTPUT_ACTIONS: OutputActions = {
  useFormula: () => undefined,
  canMovePoint: () => false,
  movePoint: async () => undefined,
  canEditMap: () => false,
  editMap: () => undefined,
  canMoveMapPoint: () => false,
  moveMapPoint: () => undefined,
};

/** What the caller keeps of a view, to stop or change the view later. */
export enum OutputViewKind {
  /** Nothing to stop: a formula, a text, a picture. */
  Still = "still",
  /** A view to stop when the cell runs again. */
  Plot = "plot",
  /** A view that can show a new result in its place. */
  Live = "live",
  /** A geometry picture: it changes in place, because the pointer may hold one of its points. */
  Geometry = "geometry",
}

export type OutputView =
  | { element: HTMLElement; kind: OutputViewKind.Still }
  | { element: HTMLElement; kind: OutputViewKind.Plot; view: PlotView }
  | { element: HTMLElement; kind: OutputViewKind.Live; view: PlotView }
  | { element: HTMLElement; kind: OutputViewKind.Geometry; view: GeometryView };

export function createOutputView(output: Output, session: EngineSession, actions: OutputActions): OutputView {
  if (output.kind === "formula") return { kind: OutputViewKind.Still, element: createFormulaView(output, (source) => actions.useFormula(source)) };
  if (output.kind === "text") return { kind: OutputViewKind.Still, element: createElement("div", { class: "output-text" }, output.text) };
  if (output.kind === "image") return { kind: OutputViewKind.Still, element: createImageView(output) };
  if (output.kind === "sound") return { kind: OutputViewKind.Still, element: createSoundView(output) };
  if (output.kind === "geometry" && output.space) {
    const shapes = output.items as unknown as SpaceItem[];
    const view = createPlotView(describeShapePlot(shapes), session.createPlotSource(-1), shapes, {
      canMovePoint: (name, at) => actions.canMovePoint(name, at),
      movePoint: (name, move) => actions.movePoint(name, move),
    });
    return { kind: OutputViewKind.Live, element: view.element, view };
  }
  if (output.kind === "geometry") {
    const view = createGeometryView(output, {
      canMovePoint: (name, at) => actions.canMovePoint(name, at),
      movePoint: (name, move) => actions.movePoint(name, move),
    });
    return { kind: OutputViewKind.Geometry, element: view.element, view };
  }
  if (output.kind === "life" || output.kind === "bitplot" || output.kind === "quantum" || output.kind === "schematic" || output.kind === "scope" || output.kind === "bode") {
    const view = output.kind === "life" ? createLifeView(output)
      : output.kind === "bitplot" ? createBitplotView(output)
      : output.kind === "quantum" ? createQuantumView(output) : createCircuitView(output);
    return { kind: OutputViewKind.Plot, element: view.element, view };
  }
  if (output.kind === "bars") {
    const bars = new BarView(output);
    const view: PlotView = {
      element: bars.element,
      stopPlot: () => bars.stopPlot(),
      freezePlot: () => undefined,
      updateOutput: (next) => {
        if (next.kind !== "bars") return false;
        bars.updateBars(next);
        return true;
      },
    };
    return { kind: OutputViewKind.Live, element: view.element, view };
  }
  if (output.kind === "search") {
    const search = new SearchView(output, {
      canEditMap: (rows) => actions.canEditMap(rows),
      editMap: (from, to) => actions.editMap(from, to),
      canMoveMapPoint: (point) => actions.canMoveMapPoint(point),
      moveMapPoint: (from, to) => actions.moveMapPoint(from, to),
    });
    const view: PlotView = {
      element: search.element,
      stopPlot: () => search.stopPlot(),
      freezePlot: () => search.freezePlot(),
      updateOutput: (next) => {
        if (next.kind !== "search") return false;
        search.updateSearch(next);
        return true;
      },
    };
    return { kind: OutputViewKind.Live, element: view.element, view };
  }
  const view = createPlotView(output, session.createPlotSource(output.id));
  return { kind: OutputViewKind.Live, element: view.element, view };
}
