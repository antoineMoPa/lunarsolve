// bitplot: the graphics card colors each pixel (i, j) when the formula is true. Dragging moves
// the view, Ctrl + wheel (or the buttons) zooms, and a formula with t runs over time.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { BitplotDescription } from "../engine/engine_client.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { buildBitplotShader } from "./bitplot_shaders.ts";
import { buildProgram, drawFullScreen, FULL_SCREEN_VERTEX_SHADER } from "../shared/gl_program.ts";

const HEIGHT = 380;
/** t counts milliseconds and starts again at this value, like the original xor-explorer. */
const TIME_LOOP_MS = 100000;
const ZOOM_STEP = 1.4;

/** Where the picture is: the cell in its bottom left corner and how many cells fit in a CSS pixel. */
interface View { originI: number; originJ: number; cellsPerPixel: number }

export function createBitplotView(bitplot: BitplotDescription): PlotView {
  const canvas = createElement("canvas", { class: "plot-canvas bitplot-canvas", tabindex: "0", role: "img", "aria-label": `Bit plot of ${bitplot.formula}` });
  canvas.style.height = `${HEIGHT}px`;
  const hasTime = /\bt\b/.test(bitplot.glsl);
  const readout = createElement("span", { class: "player-readout bitplot-readout" });
  const [startI, startJ, startSize] = bitplot.view;
  const firstView: View = { originI: startI, originJ: startJ, cellsPerPixel: startSize / HEIGHT };
  let view: View = { ...firstView };
  let isPlaying = hasTime;
  let time = 0;
  let lastTick = 0;
  let frame = 0;
  let isStopped = false;
  let hasBeenInPage = false;
  let isDirty = true;

  const playButton = createButton("⏸", "", () => setPlaying(!isPlaying), "Pause");
  const head = createElement("div", { class: "plot-head" },
    createElement("span", { class: "plot-item bitplot-formula" }, bitplot.formula),
    createElement("div", { class: "plot-tools" },
      createButton("−", "", () => zoomAt(ZOOM_STEP, canvas.clientWidth / 2, HEIGHT / 2), "Zoom out (or Ctrl + wheel)"),
      createButton("+", "", () => zoomAt(1 / ZOOM_STEP, canvas.clientWidth / 2, HEIGHT / 2), "Zoom in (or Ctrl + wheel)"),
      createButton("reset", "", () => { view = { ...firstView }; isDirty = true; }, "Show the first view again")));
  const stage = createElement("div", { class: "plot-stage" }, canvas);
  const element = createElement("div", { class: "plot" }, head, stage);
  if (hasTime) element.append(createElement("div", { class: "player" }, playButton, readout));
  else element.append(createElement("div", { class: "player" }, readout));

  const gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true });
  let program: WebGLProgram | null = null;
  if (!gl) {
    stage.append(createElement("div", { class: "automata-message" }, "This browser has no WebGL2, which this plot needs."));
  } else {
    try {
      program = buildProgram(gl, FULL_SCREEN_VERTEX_SHADER, buildBitplotShader(bitplot.glsl, bitplot.shaderHelpers));
    } catch (error) {
      stage.append(createElement("div", { class: "automata-message" }, error instanceof Error ? error.message : String(error)));
    }
  }

  function setPlaying(playing: boolean): void {
    isPlaying = playing;
    lastTick = 0;
    playButton.textContent = playing ? "⏸" : "▶";
    playButton.title = playButton.ariaLabel = playing ? "Pause" : "Play";
  }

  /** Zooms about a point of the canvas, in CSS pixels from its top left corner. */
  function zoomAt(factor: number, x: number, y: number): void {
    const cellI = view.originI + x * view.cellsPerPixel;
    const cellJ = view.originJ + (HEIGHT - y) * view.cellsPerPixel;
    const cellsPerPixel = Math.max(1e-3, Math.min(1e6, view.cellsPerPixel * factor));
    view = { originI: cellI - x * cellsPerPixel, originJ: cellJ - (HEIGHT - y) * cellsPerPixel, cellsPerPixel };
    isDirty = true;
  }

  function fitCanvas(): void {
    const width = Math.max(1, Math.round(canvas.clientWidth * devicePixelRatio));
    const height = Math.round(HEIGHT * devicePixelRatio);
    if (canvas.width === width && canvas.height === height) return;
    canvas.width = width;
    canvas.height = height;
    isDirty = true;
  }

  function drawPixels(): void {
    if (!gl || !program) return;
    fitCanvas();
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.useProgram(program);
    gl.uniform2f(gl.getUniformLocation(program, "u_origin"), view.originI, view.originJ);
    gl.uniform1f(gl.getUniformLocation(program, "u_cells_per_pixel"), view.cellsPerPixel / devicePixelRatio);
    gl.uniform1f(gl.getUniformLocation(program, "u_time"), time);
    drawFullScreen(gl);
    const centerI = Math.round(view.originI + (canvas.clientWidth / 2) * view.cellsPerPixel);
    const centerJ = Math.round(view.originJ + (HEIGHT / 2) * view.cellsPerPixel);
    readout.textContent = `${hasTime ? `t = ${Math.floor(time)} · ` : ""}i ${centerI}, j ${centerJ}, ${Math.round(HEIGHT * view.cellsPerPixel)} high`;
    canvas.dataset.view = JSON.stringify([view.originI, view.originJ, view.cellsPerPixel]);
    canvas.dataset.time = String(Math.floor(time));
  }

  function stopPlot(): void {
    if (isStopped) return;
    isStopped = true;
    cancelAnimationFrame(frame);
    gl?.getExtension("WEBGL_lose_context")?.loseContext();
    playButton.disabled = true;
  }

  function tick(now: number): void {
    if (isStopped) return;
    // A cell that was cleared or rerun leaves the page: the drawing stops with it.
    if (element.isConnected) hasBeenInPage = true;
    else if (hasBeenInPage) return stopPlot();
    if (element.isConnected) {
      if (isPlaying) {
        if (lastTick > 0) time = (time + Math.min(250, now - lastTick)) % TIME_LOOP_MS;
        lastTick = now;
        isDirty = true;
      }
      if (isDirty) {
        isDirty = false;
        drawPixels();
      }
    }
    frame = requestAnimationFrame(tick);
  }

  let drag: { x: number; y: number } | null = null;
  canvas.addEventListener("pointerdown", (event) => {
    if (event.button !== 0) return;
    canvas.setPointerCapture(event.pointerId);
    drag = { x: event.clientX, y: event.clientY };
  });
  canvas.addEventListener("pointermove", (event) => {
    if (!drag) return;
    view = {
      ...view,
      originI: view.originI - (event.clientX - drag.x) * view.cellsPerPixel,
      originJ: view.originJ + (event.clientY - drag.y) * view.cellsPerPixel,
    };
    drag = { x: event.clientX, y: event.clientY };
    isDirty = true;
  });
  const endDrag = () => { drag = null; };
  canvas.addEventListener("pointerup", endDrag);
  canvas.addEventListener("pointercancel", endDrag);
  // A plain wheel scrolls the notebook. A pinch arrives as a wheel with Ctrl.
  canvas.addEventListener("wheel", (event) => {
    if (!event.ctrlKey && !event.metaKey) return;
    event.preventDefault();
    const bounds = canvas.getBoundingClientRect();
    zoomAt(Math.exp(event.deltaY * 0.01), event.clientX - bounds.left, event.clientY - bounds.top);
  }, { passive: false });
  canvas.addEventListener("dblclick", () => { view = { ...firstView }; isDirty = true; });

  frame = requestAnimationFrame(tick);
  return { element, stopPlot, freezePlot: () => setPlaying(false) };
}
