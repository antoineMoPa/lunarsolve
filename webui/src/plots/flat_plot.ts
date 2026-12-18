// Curves and equations with two unknowns.

import { createElement } from "../shared/dom_helpers.ts";
import type { PlotDescription, PlotSource, Range } from "../engine/engine_client.ts";
import { formatReading, listTicks } from "./axis_ticks.ts";
import { readCurveValue } from "./curve_reading.ts";
import { PlotCanvas } from "./plot_canvas.ts";
import { AXIS_COLOR, getItemColor, GRID_COLOR, LABEL_COLOR, LABEL_FONT, PANEL_COLOR } from "./plot_colors.ts";

const HEIGHT = 380;

export class FlatPlot {
  readonly canvas: PlotCanvas;
  readonly element: HTMLElement;
  private readonly tooltip = createElement("div", { class: "plot-tooltip", hidden: "" });
  private readonly message = createElement("div", { class: "plot-message", hidden: "" });
  private x: Range;
  private y: Range;
  /** For each item, x and y of every point in turn. */
  private lines: Float64Array[] = [];
  private pointer: { x: number; y: number } | null = null;
  private isSampling = false;
  private needsSampling = false;
  private isStopped = false;
  private hasFittedScale = false;
  /** The `t` of animated plots. */
  private time: number;

  constructor(private readonly plot: PlotDescription, private readonly source: PlotSource) {
    [this.x, this.y] = this.copyFirstRanges();
    this.time = plot.time?.[0] ?? 0;
    this.canvas = new PlotCanvas(`Plot of ${plot.items.map((item) => item.text).join(", ")}`, HEIGHT, {
      drawPlot: (context, width, height) => this.drawPlot(context, width, height),
      moveView: (x, y) => this.moveView(x, y),
      zoomView: (factor, x, y) => this.zoomView(factor, x, y),
      resetView: () => this.resetView(),
    });
    this.element = createElement("div", { class: "plot-stage" }, this.canvas.element, this.tooltip, this.message);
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

  /** Shows the plot at another time. Requests that arrive while one is pending merge into one. */
  showTime(time: number): void {
    this.time = time;
    void this.sampleLines();
  }

  resetView(): void {
    [this.x, this.y] = this.copyFirstRanges();
    this.hasFittedScale = false;
    this.updateView();
  }

  private copyFirstRanges(): [Range, Range] {
    const [x = [-1, 1], y = [-1, 1]] = this.plot.ranges;
    return [[...x], [...y]];
  }

  /** Equations keep one scale for both axes, so that circles look round. */
  private fitEqualScale(): void {
    const unitsPerPixel = Math.max((this.x[1] - this.x[0]) / this.canvas.width, (this.y[1] - this.y[0]) / this.canvas.height);
    const growRange = ([start, end]: Range, pixels: number): Range => {
      const margin = (unitsPerPixel * pixels - (end - start)) / 2;
      return [start - margin, end + margin];
    };
    this.x = growRange(this.x, this.canvas.width);
    this.y = growRange(this.y, this.canvas.height);
  }

  private moveView(x: number, y: number): void {
    const moveX = (-x * (this.x[1] - this.x[0])) / this.canvas.width;
    const moveY = (y * (this.y[1] - this.y[0])) / this.canvas.height;
    this.x = [this.x[0] + moveX, this.x[1] + moveX];
    this.y = [this.y[0] + moveY, this.y[1] + moveY];
    this.updateView();
  }

  private zoomView(factor: number, x: number, y: number): void {
    const zoomRange = ([start, end]: Range, ratio: number): Range => {
      const center = start + (end - start) * ratio;
      const zoomed: Range = [center + (start - center) * factor, center + (end - center) * factor];
      // Beyond this, neighboring pixels would have the same number.
      const size = zoomed[1] - zoomed[0];
      return size > 1e-11 * Math.max(Math.abs(center), 1e-280) && size < 1e15 ? zoomed : [start, end];
    };
    this.x = zoomRange(this.x, x / this.canvas.width);
    this.y = zoomRange(this.y, 1 - y / this.canvas.height);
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
        const ranges: Range[] = [[...this.x], [...this.y]];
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
  }

  private locateX(value: number): number {
    return ((value - this.x[0]) / (this.x[1] - this.x[0])) * this.canvas.width;
  }

  private locateY(value: number): number {
    const position = (1 - (value - this.y[0]) / (this.y[1] - this.y[0])) * this.canvas.height;
    // Canvases lose precision on huge numbers, and steep curves reach them.
    return Math.max(-1e5, Math.min(1e5, position));
  }

  private drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void {
    if (!this.hasFittedScale) {
      // The first drawing is the first time the width is known.
      if (this.plot.shape === "contours") this.fitEqualScale();
      this.hasFittedScale = true;
      void this.sampleLines();
    }
    context.fillStyle = PANEL_COLOR;
    context.fillRect(0, 0, width, height);
    this.drawGrid(context, width, height);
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
    this.drawAxisNames(context, width);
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
      const x = this.locateX(line[index] ?? 0);
      if (isPenDown) context.lineTo(x, this.locateY(y));
      else context.moveTo(x, this.locateY(y));
      isPenDown = true;
    }
  }

  private traceSegments(context: CanvasRenderingContext2D, line: Float64Array): void {
    for (let index = 0; index + 3 < line.length; index += 4) {
      context.moveTo(this.locateX(line[index] ?? 0), this.locateY(line[index + 1] ?? 0));
      context.lineTo(this.locateX(line[index + 2] ?? 0), this.locateY(line[index + 3] ?? 0));
    }
  }

  private drawGrid(context: CanvasRenderingContext2D, width: number, height: number): void {
    const ticksX = listTicks(this.x, width / 65);
    const ticksY = listTicks(this.y, height / 45);
    const strokeLine = (color: string, startX: number, startY: number, endX: number, endY: number) => {
      context.strokeStyle = color;
      context.beginPath();
      context.moveTo(startX, startY);
      context.lineTo(endX, endY);
      context.stroke();
    };
    context.lineWidth = 1;
    const alignToPixel = (position: number) => Math.round(position) + 0.5;
    for (const { value } of ticksX) strokeLine(value === 0 ? AXIS_COLOR : GRID_COLOR, alignToPixel(this.locateX(value)), 0, alignToPixel(this.locateX(value)), height);
    for (const { value } of ticksY) strokeLine(value === 0 ? AXIS_COLOR : GRID_COLOR, 0, alignToPixel(this.locateY(value)), width, alignToPixel(this.locateY(value)));
    // The vertical axis again, over the horizontal grid lines.
    if (this.x[0] < 0 && this.x[1] > 0) strokeLine(AXIS_COLOR, alignToPixel(this.locateX(0)), 0, alignToPixel(this.locateX(0)), height);

    context.font = LABEL_FONT;
    context.fillStyle = LABEL_COLOR;
    context.textAlign = "center";
    context.textBaseline = "bottom";
    for (const { value, label } of ticksX) {
      const x = this.locateX(value);
      if (x > 45 && x < width - 20) context.fillText(label, x, height - 5);
    }
    context.textAlign = "left";
    context.textBaseline = "middle";
    for (const { value, label } of ticksY) {
      const y = this.locateY(value);
      if (y > 12 && y < height - 24) context.fillText(label, 7, y - 7);
    }
  }

  private drawAxisNames(context: CanvasRenderingContext2D, width: number): void {
    const [nameX = "x", nameY = "y"] = this.plot.axes;
    context.fillStyle = LABEL_COLOR;
    context.font = `italic ${LABEL_FONT}`;
    context.textAlign = "right";
    context.textBaseline = "bottom";
    context.fillText(nameX, width - 8, this.canvas.height - 5);
    // Formulas of curves have no name for their value.
    if (this.plot.shape === "contours") {
      context.textAlign = "left";
      context.textBaseline = "top";
      context.fillText(nameY, 7, 6);
    }
  }

  private drawPointer(context: CanvasRenderingContext2D, width: number, height: number): void {
    this.tooltip.hidden = this.pointer === null;
    if (!this.pointer) return;
    const { x, y } = this.pointer;
    const valueX = this.x[0] + (x / width) * (this.x[1] - this.x[0]);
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
      rows.push(createReadingRow(null, nameY, formatReading(this.y[1] - (y / height) * (this.y[1] - this.y[0]))));
    }
    this.tooltip.replaceChildren(...rows);
    const { offsetWidth, offsetHeight } = this.tooltip;
    const left = x + 14 + offsetWidth > width ? x - 14 - offsetWidth : x + 14;
    const top = Math.min(Math.max(6, y - offsetHeight - 10), height - offsetHeight - 6);
    this.tooltip.style.transform = `translate(${Math.max(4, left)}px, ${top}px)`;
  }
}

function createReadingRow(color: string | null, name: string, value: string): HTMLElement {
  const shortName = name.length > 40 ? `${name.slice(0, 39)}…` : name;
  return createElement("div", { class: "plot-tooltip-row" },
    color && createElement("span", { class: "plot-key", style: `--key-color: ${color}` }),
    createElement("strong", {}, value),
    createElement("span", { class: "plot-tooltip-name" }, shortName));
}
