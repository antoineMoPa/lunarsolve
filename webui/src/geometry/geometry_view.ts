import type { GeometryDescription } from "../engine/engine_client.ts";
import { renderFormulaInto } from "../formulas/formula_view.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { listLegendEntries } from "./geometry_drawing.ts";
import { GeometryPlot, type PointMover } from "./geometry_plot.ts";

export interface GeometryView extends PlotView {
  readonly isMovingPoint: boolean;
  /** Shows a new picture in the same element, with the same zoom, so that a drag goes on. */
  /** keepView: a slider or a point moved, so the view stays, and only grows to show the picture. */
  updatePicture(picture: GeometryDescription, keepView?: boolean): void;
  /** The program fails now, so the picture is an old one. */
  markOutdated(): void;
}

export function createGeometryView(picture: GeometryDescription, mover: PointMover): GeometryView {
  const plot = new GeometryPlot(picture, mover);
  const legend = createElement("div", { class: "geometry-legend" });
  const fillLegend = ({ items }: GeometryDescription) => legend.replaceChildren(...listLegendEntries(items).map((entry) => {
    const formula = createElement("span");
    renderFormulaInto(formula, entry, false);
    return createElement("span", { class: "plot-item" }, createElement("span", { class: "plot-key", style: `--key-color: ${entry.color}` }), formula);
  }));
  fillLegend(picture);
  const head = createElement("div", { class: "plot-head geometry-head" }, legend,
    createElement("div", { class: "plot-tools" },
      createButton("−", "", () => plot.canvas.zoomAtCenter(1.4), "Zoom out (or Ctrl + wheel)"),
      createButton("+", "", () => plot.canvas.zoomAtCenter(1 / 1.4), "Zoom in (or Ctrl + wheel)"),
      createButton("reset", "", () => plot.resetView(), "Show the first view again")));
  return {
    element: createElement("div", { class: "plot" }, head, plot.element),
    get isMovingPoint() { return plot.isMovingPoint; },
    updatePicture: (changed, keepView = false) => {
      fillLegend(changed);
      plot.updatePicture(changed, keepView);
    },
    markOutdated: () => plot.markOutdated(),
    freezePlot: () => undefined,
    stopPlot: () => plot.stopPlot(),
  };
}
