// What flat plots share: a view of the plane to drag and zoom, points sampled for that view, and
// the values under the pointer.

import { createElement } from "../shared/dom_helpers.ts";
import type { PlotDescription, PlotSource, Range } from "../engine/engine_client.ts";
import { PlotCanvas } from "./plot_canvas.ts";
import { PlaneView } from "./plane_view.ts";
import { PlotTooltip } from "./plot_tooltip.ts";

export abstract class PlanePlot {
  readonly canvas: PlotCanvas;
  readonly element: HTMLElement;
  protected readonly tooltip = new PlotTooltip();
  protected readonly view: PlaneView;
  protected pointer: { x: number; y: number } | null = null;
  /** The `t` of animated plots. */
  protected time: number;
  private readonly message = createElement("div", { class: "plot-message", hidden: "" });
  private isSampling = false;
  private needsSampling = false;
  private isStopped = false;
  private hasFittedScale = false;
  /** The person moved or zoomed: a new plot in the same place keeps their view. */
  private hasOwnView = false;

  constructor(protected plot: PlotDescription, protected source: PlotSource, height: number) {
    this.time = plot.time?.[0] ?? 0;
    this.canvas = new PlotCanvas(describePlot(plot), height, {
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

  /** Circles look round when both axes have the same scale. */
  protected abstract hasEqualScale(): boolean;
  /** Keeps the points of every item, for the visible ranges. */
  protected abstract sampleShapes(ranges: [Range, Range]): Promise<void>;
  protected abstract drawShapes(context: CanvasRenderingContext2D): void;
  protected abstract drawPointer(context: CanvasRenderingContext2D, width: number, height: number): void;

  stopPlot(): void {
    this.isStopped = true;
    this.canvas.stopCanvas();
  }

  /** Another plot in the same place, while a slider moves. */
  updatePlot(plot: PlotDescription, source: PlotSource): void {
    this.plot = plot;
    this.source = source;
    this.canvas.element.setAttribute("aria-label", describePlot(plot));
    if (this.hasOwnView) this.updateView();
    else this.resetView();
  }

  /** Shows the plot at another time. Requests that arrive while one is pending merge into one. */
  showTime(time: number): void {
    this.time = time;
    void this.sampleView();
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
    void this.sampleView();
  }

  /** Asks for points of the latest view only, one request at a time. */
  private async sampleView(): Promise<void> {
    this.needsSampling = true;
    if (this.isSampling) return;
    this.isSampling = true;
    try {
      while (this.needsSampling && !this.isStopped) {
        this.needsSampling = false;
        await this.sampleShapes([[...this.view.x], [...this.view.y]]);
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
    if (this.needsSampling && !this.isStopped) void this.sampleView();
  }

  private drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void {
    if (!this.hasFittedScale) {
      // The first drawing is the first time the width is known.
      if (this.hasEqualScale()) this.view.fitEqualScale();
      this.hasFittedScale = true;
      void this.sampleView();
    }
    this.drawShapes(context);
    this.drawPointer(context, width, height);
  }
}

function describePlot(plot: PlotDescription): string {
  return `Plot of ${plot.items.map((item) => item.text).join(", ")}`;
}
