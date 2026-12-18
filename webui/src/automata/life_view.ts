// The Game of Life, run by the graphics card: two textures take turns, one read, one written.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { LifeDescription } from "../engine/engine_client.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { buildProgram, drawFullScreen, FULL_SCREEN_VERTEX_SHADER } from "./gl_program.ts";
import { LIFE_DRAW_SHADER, LIFE_STEP_SHADER } from "./life_shaders.ts";

const HEIGHT = 380;
const DEFAULT_SPEED = 12;
const MAXIMUM_STEPS_PER_FRAME = 8;
const RANDOM_DENSITY = 0.3;

interface CellTexture { texture: WebGLTexture; framebuffer: WebGLFramebuffer }

function decodeCells(text: string, count: number): Uint8Array {
  const binary = atob(text);
  const cells = new Uint8Array(count);
  for (let index = 0; index < Math.min(count, binary.length); index++) cells[index] = binary.charCodeAt(index);
  return cells;
}

/** Cells as 0 or 1, from the engine's start or at random. */
function readStartCells(life: LifeDescription): Uint8Array {
  const count = life.width * life.height;
  if (life.cells !== null) return decodeCells(life.cells, count);
  return Uint8Array.from({ length: count }, () => (Math.random() < RANDOM_DENSITY ? 1 : 0));
}

function maskOf(counts: number[]): number {
  return counts.reduce((mask, count) => mask | (1 << count), 0);
}

class LifeSimulation {
  private readonly canvas: HTMLCanvasElement;
  private readonly gl: WebGL2RenderingContext;
  private readonly stepProgram: WebGLProgram;
  private readonly drawProgram: WebGLProgram;
  private readonly targets: [CellTexture, CellTexture];
  private current = 0;
  generation = 0;

  constructor(canvas: HTMLCanvasElement, private readonly life: LifeDescription) {
    const gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true });
    if (!gl) throw new Error("This browser has no WebGL2, which the Game of Life needs.");
    this.canvas = canvas;
    this.gl = gl;
    this.stepProgram = buildProgram(gl, FULL_SCREEN_VERTEX_SHADER, LIFE_STEP_SHADER);
    this.drawProgram = buildProgram(gl, FULL_SCREEN_VERTEX_SHADER, LIFE_DRAW_SHADER);
    this.targets = [this.createTarget(), this.createTarget()];
    this.resetCells();
  }

  private createTarget(): CellTexture {
    const { gl, life } = this;
    const texture = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, life.width, life.height, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    const framebuffer = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0);
    return { texture, framebuffer };
  }

  /** Goes back to the first generation. A random start is drawn again. */
  resetCells(): void {
    const { gl, life } = this;
    const cells = readStartCells(life);
    const pixels = new Uint8Array(life.width * life.height * 4);
    cells.forEach((cell, index) => pixels.fill(cell ? 255 : 0, index * 4, index * 4 + 3));
    for (let index = 0; index < cells.length; index++) pixels[index * 4 + 3] = 255;
    this.current = 0;
    this.generation = 0;
    gl.bindTexture(gl.TEXTURE_2D, this.targets[0].texture);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, life.width, life.height, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
  }

  /** Computes the next generations: each one reads the texture that the last one wrote. */
  stepGenerations(count: number): void {
    const { gl, life } = this;
    gl.useProgram(this.stepProgram);
    gl.uniform2i(gl.getUniformLocation(this.stepProgram, "u_size"), life.width, life.height);
    gl.uniform1i(gl.getUniformLocation(this.stepProgram, "u_birth"), maskOf(life.birth));
    gl.uniform1i(gl.getUniformLocation(this.stepProgram, "u_survive"), maskOf(life.survive));
    gl.uniform1i(gl.getUniformLocation(this.stepProgram, "u_cells"), 0);
    gl.viewport(0, 0, life.width, life.height);
    for (let step = 0; step < count; step++) {
      const source = this.targets[this.current]!;
      const destination = this.targets[1 - this.current]!;
      gl.bindFramebuffer(gl.FRAMEBUFFER, destination.framebuffer);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, source.texture);
      drawFullScreen(gl);
      this.current = 1 - this.current;
      this.generation++;
    }
  }

  drawWorld(): void {
    const { gl, life, canvas } = this;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.useProgram(this.drawProgram);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.targets[this.current]!.texture);
    gl.uniform1i(gl.getUniformLocation(this.drawProgram, "u_cells"), 0);
    gl.uniform2i(gl.getUniformLocation(this.drawProgram, "u_size"), life.width, life.height);
    gl.uniform2f(gl.getUniformLocation(this.drawProgram, "u_canvas"), canvas.width, canvas.height);
    gl.uniform3f(gl.getUniformLocation(this.drawProgram, "u_alive"), 0.55, 0.85, 0.6);
    gl.uniform3f(gl.getUniformLocation(this.drawProgram, "u_dead"), 0.06, 0.07, 0.1);
    gl.uniform3f(gl.getUniformLocation(this.drawProgram, "u_background"), 0.09, 0.1, 0.13);
    drawFullScreen(gl);
  }

  /** Reads the cells back from the graphics card. Slow, so only when the animation stops. */
  countLiveCells(): number {
    const { gl, life } = this;
    const pixels = new Uint8Array(life.width * life.height * 4);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.targets[this.current]!.framebuffer);
    gl.readPixels(0, 0, life.width, life.height, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
    let count = 0;
    for (let index = 0; index < pixels.length; index += 4) if ((pixels[index] ?? 0) > 127) count++;
    return count;
  }

  stopSimulation(): void {
    this.gl.getExtension("WEBGL_lose_context")?.loseContext();
  }
}

/** The world with play, pause, step, speed and restart. */
export function createLifeView(life: LifeDescription): PlotView {
  const canvas = createElement("canvas", { class: "plot-canvas life-canvas", role: "img", "aria-label": `Game of Life, rule ${life.rule}` });
  canvas.style.height = `${HEIGHT}px`;
  const head = createElement("div", { class: "plot-head" },
    createElement("span", { class: "plot-item" }, `life · ${life.rule} · ${life.width}×${life.height}`));
  const stage = createElement("div", { class: "plot-stage" }, canvas);
  const element = createElement("div", { class: "plot" }, head, stage);

  let simulation: LifeSimulation;
  try {
    simulation = new LifeSimulation(canvas, life);
  } catch (error) {
    stage.append(createElement("div", { class: "automata-message" }, error instanceof Error ? error.message : String(error)));
    return { element, stopPlot: () => undefined, freezePlot: () => undefined };
  }

  let isPlaying = true;
  let isStopped = false;
  let hasBeenInPage = false;
  let speed = DEFAULT_SPEED;
  let lastTick = 0;
  let owed = 0;
  let frame = 0;
  const playButton = createButton("⏸", "", () => setPlaying(!isPlaying), "Pause");
  const stepButton = createButton("⏭", "", () => { setPlaying(false); advance(1); }, "Next generation");
  const restartButton = createButton("↺", "", () => { simulation.resetCells(); showWorld(); }, "Start again");
  const slider = createElement("input", { type: "range", min: "1", max: "60", value: String(speed), "aria-label": "Generations per second" });
  const readout = createElement("span", { class: "player-readout" });
  element.append(createElement("div", { class: "player" }, playButton, stepButton, restartButton, slider, readout));

  /** Returns true when the canvas changed size, which clears it. */
  function fitCanvas(): boolean {
    const width = Math.max(1, Math.round(canvas.clientWidth * devicePixelRatio));
    const height = Math.round(HEIGHT * devicePixelRatio);
    if (canvas.width === width && canvas.height === height) return false;
    canvas.width = width;
    canvas.height = height;
    return true;
  }

  function showWorld(): void {
    fitCanvas();
    simulation.drawWorld();
    readout.textContent = `gen ${simulation.generation}`;
    canvas.dataset.generation = String(simulation.generation);
  }

  function recordLiveCells(): void {
    canvas.dataset.alive = String(simulation.countLiveCells());
  }

  function advance(count: number): void {
    simulation.stepGenerations(count);
    showWorld();
    if (!isPlaying) recordLiveCells();
  }

  function setPlaying(playing: boolean): void {
    isPlaying = playing;
    lastTick = 0;
    playButton.textContent = playing ? "⏸" : "▶";
    playButton.title = playButton.ariaLabel = playing ? "Pause" : "Play";
    if (!playing) recordLiveCells();
  }

  function stopPlot(): void {
    if (isStopped) return;
    isStopped = true;
    cancelAnimationFrame(frame);
    simulation.stopSimulation();
    slider.disabled = playButton.disabled = stepButton.disabled = restartButton.disabled = true;
  }

  function tick(now: number): void {
    if (isStopped) return;
    // A cell that was cleared or rerun leaves the page: the game stops with it.
    if (element.isConnected) hasBeenInPage = true;
    else if (hasBeenInPage) return stopPlot();
    if (element.isConnected) {
      if (isPlaying && lastTick > 0) {
        owed += Math.min(0.25, (now - lastTick) / 1000) * speed;
        const count = Math.min(MAXIMUM_STEPS_PER_FRAME, Math.floor(owed));
        owed -= Math.floor(owed);
        if (count > 0) advance(count);
      } else if (!isPlaying && fitCanvas()) {
        simulation.drawWorld();
      }
      lastTick = now;
    }
    frame = requestAnimationFrame(tick);
  }

  slider.addEventListener("input", () => { speed = Number(slider.value); });
  showWorld();
  recordLiveCells();
  frame = requestAnimationFrame(tick);
  return { element, stopPlot, freezePlot: () => setPlaying(false) };
}
