import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { PlotDescription, PlotSource } from "../engine/engine_client.ts";
import { renderFormulaInto } from "../formulas/formula_view.ts";
import { FlatPlot } from "./flat_plot.ts";
import { getItemColor } from "./plot_colors.ts";
import { SpacePlot } from "./space_plot.ts";

export interface PlotView { element: HTMLElement; stopPlot: () => void }

export function createPlotView(plot: PlotDescription, source: PlotSource): PlotView {
  const isFlat = plot.shape === "curves" || plot.shape === "contours";
  const drawing = isFlat ? new FlatPlot(plot, source) : new SpacePlot(plot, source);
  const head = createElement("div", { class: "plot-head" });
  plot.items.forEach((item, index) => {
    const formula = createElement("span");
    renderFormulaInto(formula, item, false);
    const key = createElement("span", { class: isFlat ? "plot-key" : "plot-key filled", style: `--key-color: ${getItemColor(index)}` });
    head.append(createElement("span", { class: "plot-item" }, plot.items.length > 1 ? key : null, formula));
  });
  head.append(createElement("div", { class: "plot-tools" },
    createButton("−", "", () => drawing.canvas.zoomAtCenter(1.4), "Zoom out (or Ctrl + wheel)"),
    createButton("+", "", () => drawing.canvas.zoomAtCenter(1 / 1.4), "Zoom in (or Ctrl + wheel)"),
    createButton("reset", "", () => drawing.resetView(), "Show the first view again")));
  return {
    element: createElement("div", { class: "plot" }, head, drawing.element),
    stopPlot: () => drawing.stopPlot(),
  };
}
