// bar_plot(rows) and histogram(data): one bar per label.

import { createElement } from "../shared/dom_helpers.ts";
import type { BarsDescription } from "../engine/engine_client.ts";
import { formatReading, listTicks } from "./axis_ticks.ts";
import { AXIS_COLOR, getItemColor, GRID_COLOR, LABEL_COLOR, LABEL_FONT, PANEL_COLOR } from "./plot_colors.ts";
import { createReadingRow, PlotTooltip } from "./plot_tooltip.ts";

const HEIGHT = 300;
const LEFT_SPACE = 48;
const RIGHT_SPACE = 10;
const TOP_SPACE = 14;
const BOTTOM_SPACE = 26;

export class BarView {
  readonly element: HTMLElement;
  private readonly canvas = createElement("canvas", { class: "plot-canvas bar-canvas", role: "img" });
  private readonly tooltip = new PlotTooltip();
  private readonly resizeObserver = new ResizeObserver(() => this.drawBars());
  private pointer: { x: number; y: number } | null = null;

  constructor(private bars: BarsDescription) {
    this.canvas.style.height = `${HEIGHT}px`;
    this.canvas.addEventListener("pointermove", (event) => {
      this.pointer = { x: event.offsetX, y: event.offsetY };
      this.drawBars();
    });
    this.canvas.addEventListener("pointerleave", () => {
      this.pointer = null;
      this.drawBars();
    });
    this.element = createElement("div", { class: "plot" }, createElement("div", { class: "plot-stage" }, this.canvas, this.tooltip.element));
    this.resizeObserver.observe(this.canvas);
  }

  updateBars(bars: BarsDescription): void {
    this.bars = bars;
    this.drawBars();
  }

  stopPlot(): void {
    this.resizeObserver.disconnect();
  }

  private drawBars(): void {
    const context = this.canvas.getContext("2d");
    const width = Math.max(1, this.canvas.clientWidth);
    if (!context) return;
    this.canvas.width = Math.round(width * devicePixelRatio);
    this.canvas.height = Math.round(HEIGHT * devicePixelRatio);
    this.canvas.setAttribute("aria-label", this.bars.text);
    context.setTransform(devicePixelRatio, 0, 0, devicePixelRatio, 0, 0);
    context.fillStyle = PANEL_COLOR;
    context.fillRect(0, 0, width, HEIGHT);

    const { labels, values } = this.bars;
    const low = Math.min(0, ...values);
    const high = Math.max(0, ...values);
    const span = high - low || 1;
    const slot = (width - LEFT_SPACE - RIGHT_SPACE) / values.length;
    const locateY = (value: number) => TOP_SPACE + ((high - value) / span) * (HEIGHT - TOP_SPACE - BOTTOM_SPACE);
    const hovered = this.pointer ? Math.floor((this.pointer.x - LEFT_SPACE) / slot) : -1;

    context.font = LABEL_FONT;
    context.textBaseline = "middle";
    context.textAlign = "right";
    for (const { value, label } of listTicks([low, low + span], HEIGHT / 45)) {
      const y = Math.round(locateY(value)) + 0.5;
      context.fillStyle = value === 0 ? AXIS_COLOR : GRID_COLOR;
      context.fillRect(LEFT_SPACE, y - 0.5, width - LEFT_SPACE - RIGHT_SPACE, 1);
      context.fillStyle = LABEL_COLOR;
      context.fillText(label, LEFT_SPACE - 7, y);
    }

    const gap = Math.min(4, slot * 0.2);
    context.fillStyle = getItemColor(0);
    values.forEach((value, index) => {
      context.globalAlpha = hovered === -1 || hovered === index ? 1 : 0.55;
      const top = locateY(Math.max(0, value));
      context.fillRect(LEFT_SPACE + index * slot + gap / 2, top, Math.max(1, slot - gap), locateY(Math.min(0, value)) - top);
    });
    context.globalAlpha = 1;
    this.drawLabels(context, labels, slot);

    const value = values[hovered];
    if (!this.pointer || value === undefined) return this.tooltip.hideTooltip();
    this.tooltip.showRows([createReadingRow(null, labels[hovered] ?? "", formatReading(value))], this.pointer.x, this.pointer.y, width, HEIGHT);
  }

  /** As many labels as fit, at even steps. */
  private drawLabels(context: CanvasRenderingContext2D, labels: string[], slot: number): void {
    const widest = Math.max(...labels.map((label) => context.measureText(label).width));
    const step = Math.max(1, Math.ceil((widest + 10) / slot));
    context.textAlign = "center";
    context.fillStyle = LABEL_COLOR;
    labels.forEach((label, index) => {
      if (index % step === 0) context.fillText(label, LEFT_SPACE + (index + 0.5) * slot, HEIGHT - BOTTOM_SPACE / 2);
    });
  }
}
