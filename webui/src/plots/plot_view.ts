import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { EngineSession, Output, PlotDescription, PlotSource } from "../engine/engine_client.ts";
import { renderFormulaInto } from "../formulas/formula_view.ts";
import { AnimationPlayer } from "./animation_player.ts";
import { ComplexPlot } from "./complex_plot.ts";
import { FlatPlot } from "./flat_plot.ts";
import { getItemColor } from "./plot_colors.ts";
import { SpacePlot } from "./space_plot.ts";

/** A longer formula would cover the plot: the legend shows its start. */
const LONGEST_LEGEND = 250;

export interface PlotView {
  element: HTMLElement;
  /** Ends the plot and frees what it holds. */
  stopPlot: () => void;
  /** Keeps the picture but stops the animation, for a plot whose engine session ended. */
  freezePlot: () => void;
  /** Shows a new result in the same place. False when only a new view can. */
  updateOutput?: (output: Output, session: EngineSession) => boolean;
}

export function createPlotView(plot: PlotDescription, source: PlotSource): PlotView {
  const isFlat = plot.shape === "curves" || plot.shape === "contours";
  const isGpu = plot.shape === "complex" || plot.shape === "fractal";
  const drawing = isGpu ? new ComplexPlot(plot) : isFlat ? new FlatPlot(plot, source) : new SpacePlot(plot, source);
  const legend = createElement("div", { class: "plot-legend" });
  fillLegend(legend, plot, isFlat);
  const head = createElement("div", { class: "plot-head" }, legend);
  head.append(createElement("div", { class: "plot-tools" },
    createButton("−", "", () => drawing.canvas.zoomAtCenter(1.4), "Zoom out (or Ctrl + wheel)"),
    createButton("+", "", () => drawing.canvas.zoomAtCenter(1 / 1.4), "Zoom in (or Ctrl + wheel)"),
    createButton("reset", "", () => drawing.resetView(), "Show the first view again")));
  const player = plot.time && new AnimationPlayer(plot.time, (time) => drawing.showTime(time));
  return {
    element: createElement("div", { class: "plot" }, head, drawing.element, player?.element),
    updateOutput: (output, session) => {
      const isSameKind = output.kind === "plot" && output.shape === plot.shape && !output.time && !plot.time;
      if (!isSameKind || !(drawing instanceof FlatPlot)) return false;
      fillLegend(legend, output, isFlat);
      drawing.updatePlot(output, session.createPlotSource(output.id));
      return true;
    },
    freezePlot: () => player?.stopPlayer(),
    stopPlot: () => {
      player?.stopPlayer();
      drawing.stopPlot();
    },
  };
}

function fillLegend(legend: HTMLElement, plot: PlotDescription, isFlat: boolean): void {
  legend.replaceChildren(...plot.items.map((item, index) => {
    const formula = createElement("span");
    if (item.text.length <= LONGEST_LEGEND) renderFormulaInto(formula, item, false);
    else {
      formula.className = "plot-long-formula";
      formula.textContent = `${item.text.slice(0, 60)}…`;
      formula.title = item.text;
    }
    const key = createElement("span", { class: isFlat ? "plot-key" : "plot-key filled", style: `--key-color: ${getItemColor(index)}` });
    return createElement("span", { class: "plot-item" }, plot.items.length > 1 ? key : null, formula);
  }));
}
