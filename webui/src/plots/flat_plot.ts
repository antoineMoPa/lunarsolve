// Curves and equations with two unknowns.

import { createElement } from "../shared/dom_helpers.ts";
import type { PlotDescription, PlotSource, Range } from "../engine/engine_client.ts";
import { formatReading } from "./axis_ticks.ts";
import { readCurveValue } from "./curve_reading.ts";
import { PlotCanvas } from "./plot_canvas.ts";
import { PlaneView } from "./plane_view.ts";
import { AXIS_COLOR, getItemColor, PANEL_COLOR } from "./plot_colors.ts";
import { createReadingRow, PlotTooltip } from "./plot_tooltip.ts";

const HEIGHT = 380;

export class FlatPlot {
  readonly canvas: PlotCanvas;
  readonly element: HTMLElement;
  private readonly tooltip = new PlotTooltip();
  private readonly message = createElement("div", { class: "plot-message", hidden: "" });
  private readonly view: PlaneView;
  /** For each item, x and y of every point in turn. */
  private lines: Float64Array[] = [];
  private pointer: { x: number; y: number } | null = null;
  private isSampling = false;
  private needsSampling = false;
  private isStopped = false;
  private hasFittedScale = false;
  /** The `t` of animated plots. */
  private time: number;

  /** The person moved or zoomed: a new plot in the same place keeps their view. */
  private hasOwnView = false;

  constructor(private plot: PlotDescription, private source: PlotSource) {
    this.time = plot.time?.[0] ?? 0;
    this.canvas = new PlotCanvas(`Plot of ${plot.items.map((item) => item.text).join(", ")}`, HEIGHT, {
      drawPlot: (context, width, height) => this.drawPlot(context, width, height),
      moveView: (x, y) => this.moveView(x, y),
      zoomView: (factor, x, y) => this.zoomView(factor, x, y),
      resetView: () => this.resetView(),
    });
    this.view = new PlaneView(...this.copyFirstRanges(), this.canvas);
    this.element = createElement("div", { class: "plot-stage" }, this.canvas.element, this.tooltip.element, this.message);
    this.canvas.element.addEventListener("pointermove", (event) => {
      this.pointer = { x: event.offsetX, y: event.offsetY };
      this.canvas.requestDrawing();
    });
    this.canvas.element.addEventListener("pointerleave", () => {
      this.pointer = null;
      this.canvas.requestDrawing();
    });
  }

  stopPlot(): void {
    this.isStopped = true;
    this.canvas.stopCanvas();
  }

  /** Other curves in the same place, while a slider moves. */
  updatePlot(plot: PlotDescription, source: PlotSource): void {
    this.plot = plot;
    this.source = source;
    this.canvas.element.setAttribute("aria-label", `Plot of ${plot.items.map((item) => item.text).join(", ")}`);
    if (this.hasOwnView) this.updateView();
    else this.resetView();
  }

  /** Shows the plot at another time. Requests that arrive while one is pending merge into one. */
  showTime(time: number): void {
    this.time = time;
    void this.sampleLines();
  }

  resetView(): void {
    [this.view.x, this.view.y] = this.copyFirstRanges();
    this.hasFittedScale = false;
    this.hasOwnView = false;
    this.updateView();
  }

  private copyFirstRanges(): [Range, Range] {
    const [x = [-1, 1], y = [-1, 1]] = this.plot.ranges;
    return [[...x], [...y]];
  }

  private moveView(x: number, y: number): void {
    this.hasOwnView = true;
    this.view.moveByPixels(x, y);
    this.updateView();
  }

  private zoomView(factor: number, x: number, y: number): void {
    this.hasOwnView = true;
    this.view.zoomAtPixel(factor, x, y);
    this.updateView();
  }

  private updateView(): void {
    this.canvas.requestDrawing();
    void this.sampleLines();
  }

  /** Asks for points of the latest view only, one request at a time. */
  private async sampleLines(): Promise<void> {
    this.needsSampling = true;
    if (this.isSampling) return;
    this.isSampling = true;
    try {
      while (this.needsSampling && !this.isStopped) {
        this.needsSampling = false;
        const ranges: Range[] = [[...this.view.x], [...this.view.y]];
        this.lines = await Promise.all(this.plot.items.map((_, index) => this.source.sampleLine(index, ranges, this.time)));
        this.canvas.requestDrawing();
      }
      this.message.hidden = true;
    } catch (error) {
      this.message.textContent = error instanceof Error ? error.message : String(error);
      this.message.hidden = this.isStopped;
    } finally {
      this.isSampling = false;
    }
    // The session of an older plot ended during the request, and a newer one waits.
    if (this.needsSampling && !this.isStopped) void this.sampleLines();
  }

  private locateY(value: number): number {
    // Canvases lose precision on huge numbers, and steep curves reach them.
    return Math.max(-1e5, Math.min(1e5, this.view.locateY(value)));
  }

  private drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void {
    if (!this.hasFittedScale) {
      // The first drawing is the first time the width is known.
      // Equations keep one scale for both axes, so that circles look round.
      if (this.plot.shape === "contours") this.view.fitEqualScale();
      this.hasFittedScale = true;
      void this.sampleLines();
    }
    this.view.drawGrid(context);
    context.lineWidth = 2;
    context.lineJoin = "round";
    context.lineCap = "round";
    this.lines.forEach((line, index) => {
      context.strokeStyle = getItemColor(index);
      context.beginPath();
      if (this.plot.shape === "curves") this.traceCurve(context, line);
      else this.traceSegments(context, line);
      context.stroke();
    });
    const [nameX = "x", nameY = "y"] = this.plot.axes;
    // Formulas of curves have no name for their value.
    this.view.drawAxisNames(context, nameX, this.plot.shape === "contours" ? nameY : null);
    this.drawPointer(context, width, height);
  }

  private traceCurve(context: CanvasRenderingContext2D, line: Float64Array): void {
    let isPenDown = false;
    for (let index = 0; index < line.length; index += 2) {
      const y = line[index + 1] ?? NaN;
      if (Number.isNaN(y)) {
        isPenDown = false;
        continue;
      }
      const x = this.view.locateX(line[index] ?? 0);
      if (isPenDown) context.lineTo(x, this.locateY(y));
      else context.moveTo(x, this.locateY(y));
      isPenDown = true;
    }
  }

  private traceSegments(context: CanvasRenderingContext2D, line: Float64Array): void {
    for (let index = 0; index + 3 < line.length; index += 4) {
      context.moveTo(this.view.locateX(line[index] ?? 0), this.locateY(line[index + 1] ?? 0));
      context.lineTo(this.view.locateX(line[index + 2] ?? 0), this.locateY(line[index + 3] ?? 0));
    }
  }

  private drawPointer(context: CanvasRenderingContext2D, width: number, height: number): void {
    if (!this.pointer) return this.tooltip.hideTooltip();
    const { x, y } = this.pointer;
    const valueX = this.view.readX(x);
    const [nameX = "x", nameY = "y"] = this.plot.axes;
    const rows = [createReadingRow(null, nameX, formatReading(valueX))];
    if (this.plot.shape === "curves") {
      context.strokeStyle = AXIS_COLOR;
      context.lineWidth = 1;
      context.beginPath();
      context.moveTo(x, 0);
      context.lineTo(x, height);
      context.stroke();
      this.lines.forEach((line, index) => {
        const value = readCurveValue(line, valueX);
        rows.push(createReadingRow(getItemColor(index), this.plot.items[index]?.text ?? "", formatReading(value)));
        if (!Number.isFinite(value)) return;
        context.fillStyle = getItemColor(index);
        context.strokeStyle = PANEL_COLOR;
        context.lineWidth = 2;
        context.beginPath();
        context.arc(x, this.locateY(value), 5, 0, 2 * Math.PI);
        context.fill();
        context.stroke();
      });
    } else {
      rows.push(createReadingRow(null, nameY, formatReading(this.view.readY(y))));
    }
    this.tooltip.showRows(rows, x, y, width, height);
  }
}
