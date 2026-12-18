import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { PlotDescription, PlotSource } from "../engine/engine_client.ts";
import { renderFormulaInto } from "../formulas/formula_view.ts";
import { AnimationPlayer } from "./animation_player.ts";
import { ComplexPlot } from "./complex_plot.ts";
import { FlatPlot } from "./flat_plot.ts";
import { getItemColor } from "./plot_colors.ts";
import { SpacePlot } from "./space_plot.ts";

export interface PlotView {
  element: HTMLElement;
  /** Ends the plot and frees what it holds. */
  stopPlot: () => void;
  /** Keeps the picture but stops the animation, for a plot whose engine session ended. */
  freezePlot: () => void;
}

export function createPlotView(plot: PlotDescription, source: PlotSource): PlotView {
  const isFlat = plot.shape === "curves" || plot.shape === "contours";
  const isGpu = plot.shape === "complex" || plot.shape === "fractal";
  const drawing = isGpu ? new ComplexPlot(plot) : isFlat ? new FlatPlot(plot, source) : new SpacePlot(plot, source);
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
  const player = plot.time && new AnimationPlayer(plot.time, (time) => drawing.showTime(time));
  return {
    element: createElement("div", { class: "plot" }, head, drawing.element, player?.element),
    freezePlot: () => player?.stopPlayer(),
    stopPlot: () => {
      player?.stopPlayer();
      drawing.stopPlot();
    },
  };
}
