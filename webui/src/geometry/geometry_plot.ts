// The canvas of a geometry picture, and the handles over the points that can move.

import type { GeometryDescription, PlanePoint } from "../engine/engine_client.ts";
import { formatReading } from "../plots/axis_ticks.ts";
import { PlaneView } from "../plots/plane_view.ts";
import { PlotCanvas } from "../plots/plot_canvas.ts";
import { createReadingRow, PlotTooltip } from "../plots/plot_tooltip.ts";
import { createElement } from "../shared/dom_helpers.ts";
import { GeometryDrawing } from "./geometry_drawing.ts";
import { chooseDragStep, writeSnappedNumber, type PointMove } from "./point_literal.ts";
import { fitPicture } from "./view_fitting.ts";

const HEIGHT = 380;
/** A click that shakes less than this does not move the point. */
const DRAG_THRESHOLD_PX = 3;

/** The notebook holds the sources that the points come from. */
export interface PointMover {
  /** True when the source gives the point of this name as plain numbers, which are `at`: 2 of them, or 3 in space. */
  canMovePoint(name: string, at: readonly number[]): boolean;
  /** Rewrites the source and runs it. Ends when no move is left to run. */
  movePoint(name: string, move: PointMove): Promise<void>;
}

export class GeometryPlot {
  readonly canvas: PlotCanvas;
  readonly element: HTMLElement;
  private readonly tooltip = new PlotTooltip();
  private readonly view: PlaneView;
  /** One button per point that can move: they take the pointer, the focus and the arrow keys. */
  private readonly handles = new Map<string, HTMLButtonElement>();
  private readonly labelDirections = new Map<string, number>();
  private drawing: GeometryDrawing;
  private pointer: { x: number; y: number } | null = null;
  private needsFit = true;
  /** The view takes in what left it, and keeps the rest. */
  private needsGrow = false;
  /** The width that the view was made for. 0 before the first drawing. */
  private drawnWidth = 0;
  private hasMovedView = false;
  private draggedName: string | null = null;
  /** Where the person put a point, until the engine answers. */
  private held: { name: string; at: PlanePoint } | null = null;
  private pendingMoveCount = 0;
  private isOutdated = false;

  constructor(private picture: GeometryDescription, private readonly mover: PointMover) {
    this.canvas = new PlotCanvas("", HEIGHT, {
      drawPlot: (context, width, height) => this.drawPlot(context, width, height),
      moveView: (x, y) => {
        this.hasMovedView = true;
        this.view.moveByPixels(x, y);
        this.canvas.requestDrawing();
      },
      zoomView: (factor, x, y) => this.zoomView(factor, x, y),
      resetView: () => this.resetView(),
    });
    this.view = new PlaneView([-1, 1], [-1, 1], this.canvas);
    this.element = createElement("div", { class: "plot-stage geometry-stage" }, this.canvas.element, this.tooltip.element);
    this.canvas.element.addEventListener("pointermove", (event) => {
      this.pointer = { x: event.offsetX, y: event.offsetY };
      this.canvas.requestDrawing();
    });
    this.canvas.element.addEventListener("pointerleave", () => {
      this.pointer = null;
      this.canvas.requestDrawing();
    });
    this.drawing = this.readPicture();
  }

  /** True from the first move of a point until its last run has ended. */
  get isMovingPoint(): boolean {
    return this.draggedName !== null || this.pendingMoveCount > 0;
  }

  updatePicture(picture: GeometryDescription, keepView = false): void {
    const isSame = JSON.stringify(picture) === JSON.stringify(this.picture);
    this.picture = picture;
    this.isOutdated = false;
    // The view stays still under a moving point, and where the person put it. While a slider moves, it only grows.
    if (!isSame && !this.isMovingPoint && !this.hasMovedView) {
      if (keepView) this.needsGrow = true;
      else this.needsFit = true;
    }
    if (!this.isMovingPoint) this.held = null;
    this.drawing = this.readPicture();
  }

  /** The program fails with the point here: the old picture stays, so that the person can move it back. */
  markOutdated(): void {
    this.isOutdated = true;
    this.element.classList.add("outdated");
  }

  resetView(): void {
    this.hasMovedView = false;
    this.needsFit = true;
    this.canvas.requestDrawing();
  }

  stopPlot(): void {
    this.canvas.stopCanvas();
  }

  private readPicture(): GeometryDrawing {
    this.element.classList.remove("outdated");
    this.canvas.element.setAttribute("aria-label", this.picture.text);
    this.updateHandles();
    this.canvas.requestDrawing();
    return new GeometryDrawing(this.picture.items, this.labelDirections);
  }

  private zoomView(factor: number, x: number, y: number): void {
    const { x: oldX, y: oldY } = this.view;
    this.view.zoomAtPixel(factor, x, y);
    // At the limits only one axis may refuse, but both keep one scale.
    if (this.view.x === oldX || this.view.y === oldY) [this.view.x, this.view.y] = [oldX, oldY];
    this.hasMovedView = true;
    this.canvas.requestDrawing();
  }

  private drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void {
    // The canvas has no size before the page lays it out.
    if (width <= 1) return;
    if (!this.needsFit && width !== this.drawnWidth) {
      // Both axes keep one scale when the page gets wider.
      const [start, end] = this.view.x;
      const change = ((end - start) * (width / this.drawnWidth - 1)) / 2;
      this.view.x = [start - change, end + change];
    }
    this.drawnWidth = width;
    if (this.needsFit) {
      const { x, y } = fitPicture(this.picture.items);
      [this.view.x, this.view.y] = [x, y];
      this.view.fitEqualScale();
      this.needsFit = false;
    } else if (this.needsGrow) {
      const { x, y } = fitPicture(this.picture.items);
      const isInView = x[0] >= this.view.x[0] && x[1] <= this.view.x[1] && y[0] >= this.view.y[0] && y[1] <= this.view.y[1];
      if (!isInView) {
        this.view.x = [Math.min(x[0], this.view.x[0]), Math.max(x[1], this.view.x[1])];
        this.view.y = [Math.min(y[0], this.view.y[0]), Math.max(y[1], this.view.y[1])];
        this.view.fitEqualScale();
      }
      this.needsGrow = false;
    }
    // The name of the axis is there.
    this.view.drawGrid(context, 32);
    this.view.drawAxisNames(context, "x", "y");
    this.drawing.drawItems(context, this.view, { width, height }, new Set(this.handles.keys()), this.held);
    this.placeHandles(width, height);
    if (!this.pointer) return this.tooltip.hideTooltip();
    const { x, y } = this.pointer;
    this.tooltip.showRows([
      createReadingRow(null, "x", formatReading(this.view.readX(x))),
      createReadingRow(null, "y", formatReading(this.view.readY(y))),
    ], x, y, width, height);
  }

  private findPoint(name: string): PlanePoint | null {
    if (this.held?.name === name) return this.held.at;
    for (const item of this.picture.items) if (item.shape === "point" && item.label === name) return item.at;
    return null;
  }

  private updateHandles(): void {
    const movable = new Set<string>();
    for (const item of this.picture.items) {
      if (item.shape === "point" && item.label !== null && this.mover.canMovePoint(item.label, item.at)) movable.add(item.label);
    }
    for (const [name, handle] of this.handles) {
      // Removing the handle under the pointer would end the drag.
      if (movable.has(name) || name === this.draggedName) continue;
      handle.remove();
      this.handles.delete(name);
    }
    for (const name of movable) {
      if (this.handles.has(name)) continue;
      const handle = this.createHandle(name);
      this.handles.set(name, handle);
      this.element.append(handle);
    }
  }

  private placeHandles(width: number, height: number): void {
    for (const [name, handle] of this.handles) {
      const at = this.findPoint(name);
      const x = at ? this.view.locateX(at[0]) : -1;
      const y = at ? this.view.locateY(at[1]) : -1;
      const isVisible = x >= 0 && y >= 0 && x <= width && y <= height;
      // A hidden button loses the focus and the pointer, so the one in use waits at the edge.
      handle.hidden = !isVisible && name !== this.draggedName && document.activeElement !== handle;
      handle.style.transform = `translate(${Math.max(0, Math.min(width, x))}px, ${Math.max(0, Math.min(height, y))}px)`;
      if (at) handle.setAttribute("aria-label", `Point ${name} at ${formatReading(at[0])}, ${formatReading(at[1])}. Drag it or use the arrow keys.`);
    }
  }

  private createHandle(name: string): HTMLButtonElement {
    const handle = createElement("button", { class: "geometry-handle", type: "button", "data-point": name });
    let start: { x: number; y: number; at: PlanePoint; hasMoved: boolean } | null = null;
    handle.addEventListener("pointerdown", (event) => {
      const at = this.findPoint(name);
      if (event.button !== 0 || !at) return;
      handle.setPointerCapture(event.pointerId);
      start = { x: event.clientX, y: event.clientY, at, hasMoved: false };
      this.draggedName = name;
    });
    handle.addEventListener("pointermove", (event) => {
      if (!start) return;
      start.hasMoved ||= Math.hypot(event.clientX - start.x, event.clientY - start.y) >= DRAG_THRESHOLD_PX;
      if (!start.hasMoved) return;
      const unitsPerPixel = this.getUnitsPerPixel();
      const step = chooseDragStep(unitsPerPixel);
      this.requestMove(name, {
        x: writeSnappedNumber(start.at[0] + (event.clientX - start.x) * unitsPerPixel, step),
        y: writeSnappedNumber(start.at[1] - (event.clientY - start.y) * unitsPerPixel, step),
      });
    });
    const endDrag = () => {
      if (!start) return;
      start = null;
      this.draggedName = null;
      this.releaseHeldPoint();
    };
    handle.addEventListener("pointerup", endDrag);
    handle.addEventListener("pointercancel", endDrag);
    handle.addEventListener("keydown", (event) => this.handleKey(event, name));
    // A pinch over a point zooms like one next to it.
    handle.addEventListener("wheel", (event) => {
      if (!event.ctrlKey && !event.metaKey) return;
      event.preventDefault();
      this.canvas.element.dispatchEvent(new WheelEvent("wheel", event));
    }, { passive: false });
    return handle;
  }

  private getUnitsPerPixel(): number {
    return (this.view.x[1] - this.view.x[0]) / this.canvas.width;
  }

  private handleKey(event: KeyboardEvent, name: string): void {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    const steps: Record<string, [number, number]> = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] };
    const direction = steps[event.key];
    const at = this.findPoint(name);
    if (!direction || !at) return;
    event.preventDefault();
    const step = chooseDragStep(this.getUnitsPerPixel());
    // The other coordinate keeps its exact text, like 1/3.
    this.requestMove(name, {
      x: direction[0] === 0 ? null : writeSnappedNumber(at[0] + direction[0] * step, step),
      y: direction[1] === 0 ? null : writeSnappedNumber(at[1] + direction[1] * step, step),
    });
  }

  private requestMove(name: string, move: PointMove): void {
    const old = this.findPoint(name);
    if (!old) return;
    const at: PlanePoint = [move.x === null ? old[0] : Number(move.x), move.y === null ? old[1] : Number(move.y)];
    if (at[0] === old[0] && at[1] === old[1]) return;
    this.held = { name, at };
    this.canvas.requestDrawing();
    this.pendingMoveCount += 1;
    void this.mover.movePoint(name, move).finally(() => {
      this.pendingMoveCount -= 1;
      this.releaseHeldPoint();
    });
  }

  /** The picture of the engine has the point in its place now. */
  private releaseHeldPoint(): void {
    if (this.isMovingPoint || this.isOutdated) return;
    this.held = null;
    this.updateHandles();
    this.canvas.requestDrawing();
  }
}
