// The visible part of the plane, and its grid: what plots and geometry pictures share.

import type { Range } from "../engine/engine_client.ts";
import { listTicks } from "./axis_ticks.ts";
import { AXIS_COLOR, GRID_COLOR, LABEL_COLOR, LABEL_FONT, PANEL_COLOR } from "./plot_colors.ts";

export class PlaneView {
  /** `size` is the canvas, whose width changes with the page. */
  constructor(public x: Range, public y: Range, private readonly size: { width: number; height: number }) {}

  /** Equal scales for both axes, so that circles look round. The ranges only grow. */
  fitEqualScale(): void {
    const unitsPerPixel = Math.max((this.x[1] - this.x[0]) / this.size.width, (this.y[1] - this.y[0]) / this.size.height);
    const growRange = ([start, end]: Range, pixels: number): Range => {
      const margin = (unitsPerPixel * pixels - (end - start)) / 2;
      return [start - margin, end + margin];
    };
    this.x = growRange(this.x, this.size.width);
    this.y = growRange(this.y, this.size.height);
  }

  moveByPixels(x: number, y: number): void {
    const moveX = (-x * (this.x[1] - this.x[0])) / this.size.width;
    const moveY = (y * (this.y[1] - this.y[0])) / this.size.height;
    this.x = [this.x[0] + moveX, this.x[1] + moveX];
    this.y = [this.y[0] + moveY, this.y[1] + moveY];
  }

  /** A factor below 1 zooms in. The position, in pixels, stays in place. */
  zoomAtPixel(factor: number, x: number, y: number): void {
    const zoomRange = ([start, end]: Range, ratio: number): Range | null => {
      const center = start + (end - start) * ratio;
      const zoomed: Range = [center + (start - center) * factor, center + (end - center) * factor];
      // Beyond this, neighboring pixels would have the same number.
      const size = zoomed[1] - zoomed[0];
      return size > 1e-11 * Math.max(Math.abs(center), 1e-280) && size < 1e15 ? zoomed : null;
    };
    this.x = zoomRange(this.x, x / this.size.width) ?? this.x;
    this.y = zoomRange(this.y, 1 - y / this.size.height) ?? this.y;
  }

  locateX(value: number): number {
    return ((value - this.x[0]) / (this.x[1] - this.x[0])) * this.size.width;
  }

  locateY(value: number): number {
    return (1 - (value - this.y[0]) / (this.y[1] - this.y[0])) * this.size.height;
  }

  readX(pixel: number): number {
    return this.x[0] + (pixel / this.size.width) * (this.x[1] - this.x[0]);
  }

  readY(pixel: number): number {
    return this.y[1] - (pixel / this.size.height) * (this.y[1] - this.y[0]);
  }

  /** Numbers of the vertical axis stay out of the `topSpace` pixels at the top. */
  drawGrid(context: CanvasRenderingContext2D, topSpace = 12): void {
    const { width, height } = this.size;
    context.fillStyle = PANEL_COLOR;
    context.fillRect(0, 0, width, height);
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

    this.drawTickLabels(context, LABEL_COLOR, topSpace);
  }

  drawTickLabels(context: CanvasRenderingContext2D, color: string, topSpace = 12): void {
    const { width, height } = this.size;
    const ticksX = listTicks(this.x, width / 65);
    const ticksY = listTicks(this.y, height / 45);
    context.font = LABEL_FONT;
    context.fillStyle = color;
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
      if (y > topSpace && y < height - 24) context.fillText(label, 7, y - 7);
    }
  }

  /** The name of the vertical axis is null where its values have none. */
  drawAxisNames(context: CanvasRenderingContext2D, nameX: string, nameY: string | null, color: string = LABEL_COLOR): void {
    context.fillStyle = color;
    context.font = `italic ${LABEL_FONT}`;
    context.textAlign = "right";
    context.textBaseline = "bottom";
    context.fillText(nameX, this.size.width - 8, this.size.height - 5);
    if (nameY === null) return;
    context.textAlign = "left";
    context.textBaseline = "top";
    context.fillText(nameY, 7, 6);
  }
}
