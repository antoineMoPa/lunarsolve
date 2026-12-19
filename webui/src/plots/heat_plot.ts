// heatmap(f) with up to two unknowns: the color of each point is the value of the formula.

import type { Grid, PlotDescription, PlotSource, Range } from "../engine/engine_client.ts";
import { formatReading } from "./axis_ticks.ts";
import { ColorScale } from "./color_scale.ts";
import { PlanePlot } from "./plane_plot.ts";
import { PANEL_COLOR, TEXT_COLOR } from "./plot_colors.ts";
import { createReadingRow } from "./plot_tooltip.ts";

const HEIGHT = 420;
/** Beyond this, one axis is much longer than the other, and equal scales would leave a thin strip. */
const LARGEST_RATIO = 3;

interface Picture { ranges: [Range, Range]; grid: Grid; colors: HTMLCanvasElement }

export class HeatPlot extends PlanePlot {
  private picture: Picture | null = null;

  constructor(plot: PlotDescription, source: PlotSource) {
    super(plot, source, HEIGHT);
    this.fitStage();
  }

  override updatePlot(plot: PlotDescription, source: PlotSource): void {
    super.updatePlot(plot, source);
    this.fitStage();
  }

  /** The map has the proportions of its ranges, when there is room. */
  private fitStage(): void {
    this.element.style.maxWidth = this.hasEqualScale() ? `${Math.round(HEIGHT * this.measureRatio())}px` : "";
  }

  private measureRatio(): number {
    const [x = [-1, 1], y = [-1, 1]] = this.plot.ranges;
    return (x[1] - x[0]) / (y[1] - y[0]);
  }

  protected hasEqualScale(): boolean {
    const ratio = this.measureRatio();
    return ratio <= LARGEST_RATIO && ratio >= 1 / LARGEST_RATIO;
  }

  protected async sampleShapes(ranges: [Range, Range]): Promise<void> {
    const scale = new ColorScale(this.plot.colorRange ?? [-1, 1]);
    const grid = await this.source.sampleGrid(0, ranges, this.time);
    this.picture = { ranges, grid, colors: paintGrid(grid, scale) };
  }

  protected drawShapes(context: CanvasRenderingContext2D): void {
    this.view.drawGrid(context);
    if (this.picture) {
      const { ranges: [x, y], colors } = this.picture;
      // Points are in the middle of the pixels of `colors`, and the ranges go from the first point to the last.
      const [left, right, top, bottom] = [this.view.locateX(x[0]), this.view.locateX(x[1]), this.view.locateY(y[1]), this.view.locateY(y[0])];
      context.imageSmoothingEnabled = true;
      context.drawImage(colors, 0.5, 0.5, colors.width - 1, colors.height - 1, left, top, right - left, bottom - top);
    }
    // A dark edge keeps the numbers readable on every color.
    context.save();
    context.shadowColor = PANEL_COLOR;
    context.shadowBlur = 4;
    const [nameX = "x", nameY = "y"] = this.plot.axes;
    for (let pass = 0; pass < 3; pass += 1) {
      this.view.drawTickLabels(context, TEXT_COLOR, 22);
      this.view.drawAxisNames(context, nameX, nameY, TEXT_COLOR);
    }
    context.restore();
  }

  protected drawPointer(_context: CanvasRenderingContext2D, width: number, height: number): void {
    if (!this.pointer || !this.picture) return this.tooltip.hideTooltip();
    const { x, y } = this.pointer;
    const [valueX, valueY] = [this.view.readX(x), this.view.readY(y)];
    const value = readGridValue(this.picture, valueX, valueY);
    const [nameX = "x", nameY = "y"] = this.plot.axes;
    const color = new ColorScale(this.plot.colorRange ?? [-1, 1]).getColor(value);
    this.tooltip.showRows([
      createReadingRow(null, nameX, formatReading(valueX)),
      createReadingRow(null, nameY, formatReading(valueY)),
      createReadingRow(Number.isNaN(value) ? null : `rgb(${color.join(" ")})`, "value", formatReading(value)),
    ], x, y, width, height);
  }
}

/** One pixel per point, the largest y at the top. Points without a value stay clear. */
function paintGrid({ sides: [columns = 1, rows = 1], values }: Grid, scale: ColorScale): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = columns;
  canvas.height = rows;
  const pixels = new ImageData(columns, rows);
  values.forEach((value, index) => {
    if (Number.isNaN(value)) return;
    const row = rows - 1 - Math.floor(index / columns);
    pixels.data.set([...scale.getColor(value), 255], (row * columns + (index % columns)) * 4);
  });
  canvas.getContext("2d")?.putImageData(pixels, 0, 0);
  return canvas;
}

/** Between the four nearest points. NaN outside the grid, or next to a point without a value. */
function readGridValue({ ranges, grid }: Picture, x: number, y: number): number {
  const [columns = 1, rows = 1] = grid.sides;
  const locateOnAxis = (value: number, [start, end]: Range, side: number) => ((value - start) / (end - start)) * (side - 1);
  const [column, row] = [locateOnAxis(x, ranges[0], columns), locateOnAxis(y, ranges[1], rows)];
  if (column < 0 || row < 0 || column > columns - 1 || row > rows - 1) return NaN;
  const [left, low] = [Math.min(columns - 2, Math.floor(column)), Math.min(rows - 2, Math.floor(row))];
  const [across, up] = [column - left, row - low];
  const readPoint = (stepX: number, stepY: number) => grid.values[(low + stepY) * columns + left + stepX] ?? NaN;
  return (readPoint(0, 0) * (1 - across) + readPoint(1, 0) * across) * (1 - up)
    + (readPoint(0, 1) * (1 - across) + readPoint(1, 1) * across) * up;
}
