// Complex plots: the graphics card draws every pixel from the formula, on each frame.
// Dragging and zooming only change the uniforms, so the view follows the pointer at once.

import { createElement } from "../shared/dom_helpers.ts";
import type { PlotDescription, Range } from "../engine/engine_client.ts";
import { buildFragmentShader, VERTEX_SHADER } from "./complex_shaders.ts";

const HEIGHT = 380;

interface View { centerX: number; centerY: number; unitsPerPixel: number }

export class ComplexPlot {
  readonly element: HTMLElement;
  /** What the plot toolbar calls. */
  readonly canvas = { zoomAtCenter: (factor: number) => this.zoomView(factor, this.width / 2, HEIGHT / 2) };
  private readonly surface = createElement("canvas", { class: "plot-canvas", tabindex: "0", role: "img" });
  private readonly readout = createElement("div", { class: "plot-tooltip", hidden: "" });
  private readonly message = createElement("div", { class: "plot-message", hidden: "" });
  private readonly gl: WebGL2RenderingContext | null;
  private program: WebGLProgram | null = null;
  private view: View | null = null;
  private firstUnitsPerPixel = 1;
  private width = 1;
  private frame = 0;
  /** The `t` of animated plots. */
  private time: number;
  private resizeObserver: ResizeObserver | null = null;

  constructor(private readonly plot: PlotDescription) {
    this.time = plot.time?.[0] ?? 0;
    this.surface.style.height = `${HEIGHT}px`;
    this.surface.setAttribute("aria-label", `Plot of ${plot.items[0]?.text ?? "a complex formula"}`);
    this.element = createElement("div", { class: "plot-stage" }, this.surface, this.readout, this.message);
    this.gl = this.surface.getContext("webgl2", { preserveDrawingBuffer: true });
    if (!this.gl) {
      this.showMessage("This browser has no WebGL2, which this plot needs.");
      return;
    }
    this.compileProgram(this.gl);
    this.resizeObserver = new ResizeObserver(() => this.fitWidth());
    this.resizeObserver.observe(this.surface);
    this.listenToPointer();
    this.surface.addEventListener("wheel", (event) => this.handleWheel(event), { passive: false });
    this.surface.addEventListener("dblclick", () => this.resetView());
    this.surface.addEventListener("keydown", (event) => this.handleKey(event));
  }

  stopPlot(): void {
    cancelAnimationFrame(this.frame);
    this.resizeObserver?.disconnect();
  }

  /** Shows the plot at another time: the graphics card only needs the new number. */
  showTime(time: number): void {
    this.time = time;
    this.requestDrawing();
  }

  resetView(): void {
    this.view = this.fitRanges();
    this.requestDrawing();
  }

  private showMessage(text: string): void {
    this.message.textContent = text;
    this.message.hidden = false;
  }

  private compileProgram(gl: WebGL2RenderingContext): void {
    const fragment = buildFragmentShader(this.plot);
    if (fragment === null) return this.showMessage("This plot has no formula for the graphics card.");
    const compile = (type: number, source: string): WebGLShader => {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader) ?? "shader error");
      return shader;
    };
    try {
      const program = gl.createProgram()!;
      gl.attachShader(program, compile(gl.VERTEX_SHADER, VERTEX_SHADER));
      gl.attachShader(program, compile(gl.FRAGMENT_SHADER, fragment));
      gl.linkProgram(program);
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) ?? "link error");
      gl.useProgram(program);
      // One triangle that covers the canvas.
      gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
      const corner = gl.getAttribLocation(program, "corner");
      gl.enableVertexAttribArray(corner);
      gl.vertexAttribPointer(corner, 2, gl.FLOAT, false, 0, 0);
      this.program = program;
    } catch (error) {
      this.showMessage(`The graphics card cannot draw this formula: ${error instanceof Error ? error.message : String(error)}`);
    }
  }

  /** The view that shows the ranges of the plot with square pixels. */
  private fitRanges(): View {
    const [x = [-2, 2], y = [-2, 2]] = this.plot.ranges as Range[];
    const unitsPerPixel = Math.max((x[1] - x[0]) / this.width, (y[1] - y[0]) / HEIGHT);
    this.firstUnitsPerPixel = unitsPerPixel;
    return { centerX: (x[0] + x[1]) / 2, centerY: (y[0] + y[1]) / 2, unitsPerPixel };
  }

  private fitWidth(): void {
    this.width = Math.max(1, this.surface.clientWidth);
    this.surface.width = Math.round(this.width * devicePixelRatio);
    this.surface.height = Math.round(HEIGHT * devicePixelRatio);
    // The first time the width is known, the plot picks its scale.
    this.view ??= this.fitRanges();
    this.requestDrawing();
  }

  private requestDrawing(): void {
    cancelAnimationFrame(this.frame);
    this.frame = requestAnimationFrame(() => this.drawFrame());
  }

  /** Deeper views need more steps to tell the inside from the outside. */
  private chooseIterations(view: View): number {
    const base = this.plot.items[0]?.iterations ?? 200;
    const depth = Math.max(0, Math.log2(this.firstUnitsPerPixel / view.unitsPerPixel));
    return Math.min(5000, Math.round(base + 40 * depth));
  }

  private drawFrame(): void {
    const { gl, program, view } = this;
    if (!gl || !program || !view) return;
    gl.viewport(0, 0, this.surface.width, this.surface.height);
    gl.uniform2f(gl.getUniformLocation(program, "uCenter"), view.centerX, view.centerY);
    gl.uniform1f(gl.getUniformLocation(program, "uUnitsPerPixel"), view.unitsPerPixel / devicePixelRatio);
    gl.uniform2f(gl.getUniformLocation(program, "uResolution"), this.surface.width, this.surface.height);
    gl.uniform1f(gl.getUniformLocation(program, "uTime"), this.time);
    gl.uniform1i(gl.getUniformLocation(program, "uIterations"), this.chooseIterations(view));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  private moveView(x: number, y: number): void {
    if (!this.view) return;
    this.view = { ...this.view, centerX: this.view.centerX - x * this.view.unitsPerPixel, centerY: this.view.centerY + y * this.view.unitsPerPixel };
    this.requestDrawing();
  }

  /** A factor below 1 zooms in. The position is in pixels from the top left corner. */
  private zoomView(factor: number, x: number, y: number): void {
    const view = this.view;
    if (!view) return;
    const unitsPerPixel = view.unitsPerPixel * factor;
    // Beyond this, a 32-bit graphics card cannot tell neighboring pixels apart.
    const size = Math.max(1, Math.abs(view.centerX), Math.abs(view.centerY));
    if (unitsPerPixel < 1e-6 * size || unitsPerPixel > 1e6) return;
    const [pointX, pointY] = this.locatePoint(x, y);
    this.view = {
      unitsPerPixel,
      centerX: pointX - (pointX - view.centerX) * factor,
      centerY: pointY - (pointY - view.centerY) * factor,
    };
    this.requestDrawing();
  }

  private locatePoint(x: number, y: number): [number, number] {
    const view = this.view!;
    return [view.centerX + (x - this.width / 2) * view.unitsPerPixel, view.centerY - (y - HEIGHT / 2) * view.unitsPerPixel];
  }

  private listenToPointer(): void {
    let last: { x: number; y: number } | null = null;
    this.surface.addEventListener("pointerdown", (event) => {
      if (event.button !== 0) return;
      this.surface.setPointerCapture(event.pointerId);
      last = { x: event.clientX, y: event.clientY };
    });
    this.surface.addEventListener("pointermove", (event) => {
      this.showReading(event.offsetX, event.offsetY);
      if (!last) return;
      this.moveView(event.clientX - last.x, event.clientY - last.y);
      last = { x: event.clientX, y: event.clientY };
    });
    this.surface.addEventListener("pointerleave", () => (this.readout.hidden = true));
    const endDrag = () => (last = null);
    this.surface.addEventListener("pointerup", endDrag);
    this.surface.addEventListener("pointercancel", endDrag);
  }

  /** Shows the complex number under the pointer. */
  private showReading(x: number, y: number): void {
    if (!this.view) return;
    const [real, imaginary] = this.locatePoint(x, y);
    const decimals = Math.max(2, Math.ceil(-Math.log10(this.view.unitsPerPixel)) + 2);
    const sign = imaginary < 0 ? "−" : "+";
    this.readout.textContent = `${real.toFixed(decimals)} ${sign} ${Math.abs(imaginary).toFixed(decimals)}i`;
    this.readout.hidden = false;
    this.readout.style.transform = `translate(${Math.min(x + 12, this.width - 150)}px, ${Math.max(y - 30, 4)}px)`;
  }

  /** A plain wheel scrolls the page. A pinch arrives as a wheel with Ctrl. */
  private handleWheel(event: WheelEvent): void {
    if (!event.ctrlKey && !event.metaKey) return;
    event.preventDefault();
    const bounds = this.surface.getBoundingClientRect();
    const speed = event.deltaMode === WheelEvent.DOM_DELTA_LINE ? 0.05 : 0.01;
    const factor = Math.exp(Math.max(-0.5, Math.min(0.5, event.deltaY * speed)));
    this.zoomView(factor, event.clientX - bounds.left, event.clientY - bounds.top);
  }

  private handleKey(event: KeyboardEvent): void {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    const moves: Record<string, [number, number]> = { ArrowLeft: [30, 0], ArrowRight: [-30, 0], ArrowUp: [0, 30], ArrowDown: [0, -30] };
    const move = moves[event.key];
    if (move) this.moveView(...move);
    else if (event.key === "+" || event.key === "=") this.canvas.zoomAtCenter(0.8);
    else if (event.key === "-") this.canvas.zoomAtCenter(1.25);
    else if (event.key === "0") this.resetView();
    else return;
    event.preventDefault();
  }
}
