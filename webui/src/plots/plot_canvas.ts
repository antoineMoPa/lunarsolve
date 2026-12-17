// What 2D and 3D plots share: a sharp canvas, dragging, zooming and keys.

import { createElement } from "../shared/dom_helpers.ts";

export interface CanvasActions {
  drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void;
  moveView(x: number, y: number): void;
  /** A factor below 1 zooms in. The position is in pixels from the top left corner. */
  zoomView(factor: number, x: number, y: number): void;
  resetView(): void;
}

export class PlotCanvas {
  readonly element = createElement("canvas", { class: "plot-canvas", tabindex: "0", role: "img" });
  width = 1;
  height = 1;
  private frame = 0;
  private readonly resizeObserver: ResizeObserver;

  constructor(label: string, height: number, private readonly actions: CanvasActions) {
    this.height = height;
    this.element.style.height = `${height}px`;
    this.element.setAttribute("aria-label", label);
    this.resizeObserver = new ResizeObserver(() => this.fitWidth());
    this.resizeObserver.observe(this.element);
    this.listenToPointer();
    this.element.addEventListener("wheel", (event) => this.handleWheel(event), { passive: false });
    this.element.addEventListener("dblclick", () => actions.resetView());
    this.element.addEventListener("keydown", (event) => this.handleKey(event));
  }

  stopCanvas(): void {
    cancelAnimationFrame(this.frame);
    this.resizeObserver.disconnect();
  }

  /** Draws once before the next picture, however often this is called. */
  requestDrawing(): void {
    cancelAnimationFrame(this.frame);
    this.frame = requestAnimationFrame(() => {
      const context = this.element.getContext("2d");
      if (!context) return;
      context.setTransform(devicePixelRatio, 0, 0, devicePixelRatio, 0, 0);
      this.actions.drawPlot(context, this.width, this.height);
    });
  }

  zoomAtCenter(factor: number): void {
    this.actions.zoomView(factor, this.width / 2, this.height / 2);
  }

  private fitWidth(): void {
    this.width = Math.max(1, this.element.clientWidth);
    this.element.width = Math.round(this.width * devicePixelRatio);
    this.element.height = Math.round(this.height * devicePixelRatio);
    this.requestDrawing();
  }

  private listenToPointer(): void {
    let last: { x: number; y: number } | null = null;
    this.element.addEventListener("pointerdown", (event) => {
      if (event.button !== 0) return;
      this.element.setPointerCapture(event.pointerId);
      last = { x: event.clientX, y: event.clientY };
    });
    this.element.addEventListener("pointermove", (event) => {
      if (!last) return;
      this.actions.moveView(event.clientX - last.x, event.clientY - last.y);
      last = { x: event.clientX, y: event.clientY };
    });
    const endDrag = () => (last = null);
    this.element.addEventListener("pointerup", endDrag);
    this.element.addEventListener("pointercancel", endDrag);
  }

  /** A plain wheel scrolls the page. A pinch arrives as a wheel with Ctrl. */
  private handleWheel(event: WheelEvent): void {
    if (!event.ctrlKey && !event.metaKey) return;
    event.preventDefault();
    const bounds = this.element.getBoundingClientRect();
    const speed = event.deltaMode === WheelEvent.DOM_DELTA_LINE ? 0.05 : 0.01;
    const factor = Math.exp(Math.max(-0.5, Math.min(0.5, event.deltaY * speed)));
    this.actions.zoomView(factor, event.clientX - bounds.left, event.clientY - bounds.top);
  }

  private handleKey(event: KeyboardEvent): void {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    const moves: Record<string, [number, number]> = { ArrowLeft: [30, 0], ArrowRight: [-30, 0], ArrowUp: [0, 30], ArrowDown: [0, -30] };
    const move = moves[event.key];
    if (move) this.actions.moveView(...move);
    else if (event.key === "+" || event.key === "=") this.zoomAtCenter(0.8);
    else if (event.key === "-") this.zoomAtCenter(1.25);
    else if (event.key === "0") this.actions.resetView();
    else return;
    event.preventDefault();
  }
}
