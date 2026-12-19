// Curves and equations with two unknowns.

import type { PlotDescription, PlotSource, Range } from "../engine/engine_client.ts";
import { formatReading } from "./axis_ticks.ts";
import { readCurveValue } from "./curve_reading.ts";
import { PlanePlot } from "./plane_plot.ts";
import { AXIS_COLOR, getItemColor, PANEL_COLOR } from "./plot_colors.ts";
import { createReadingRow } from "./plot_tooltip.ts";

const HEIGHT = 380;

export class FlatPlot extends PlanePlot {
  /** For each item, x and y of every point in turn. */
  private lines: Float64Array[] = [];

  constructor(plot: PlotDescription, source: PlotSource) {
    super(plot, source, HEIGHT);
  }

  protected hasEqualScale(): boolean {
    return this.plot.shape === "contours";
  }

  protected async sampleShapes(ranges: [Range, Range]): Promise<void> {
    this.lines = await Promise.all(this.plot.items.map((_, index) => this.source.sampleLine(index, ranges, this.time)));
  }

  private locateY(value: number): number {
    // Canvases lose precision on huge numbers, and steep curves reach them.
    return Math.max(-1e5, Math.min(1e5, this.view.locateY(value)));
  }

  protected drawShapes(context: CanvasRenderingContext2D): void {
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

  protected drawPointer(context: CanvasRenderingContext2D, width: number, height: number): void {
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
