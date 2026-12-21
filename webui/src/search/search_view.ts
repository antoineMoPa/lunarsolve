// explore(map, methods...): the searches side by side, one explored cell per step.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { MapOutline, PlanePoint, SearchDescription, SearchRun } from "../engine/engine_client.ts";
import { plotTheme } from "../plots/plot_colors.ts";
import { paintMapCell } from "./map_literal.ts";

export interface MapEditor {
  /** True when a cell holds these rows as texts. */
  canEditMap(rows: string[]): boolean;
  editMap(from: string[], to: string[]): void;
  /** True when a cell holds this point as two plain numbers. */
  canMoveMapPoint(point: PlanePoint): boolean;
  moveMapPoint(from: PlanePoint, to: PlanePoint): void;
}

const CELL_SIZE = 28;
/** The first play takes about this long. */
const PLAY_SECONDS = 5;
const SLOWEST_STEPS_PER_SECOND = 12;
const DISTANCE_COLORS = [[59, 47, 127], [42, 120, 142], [34, 168, 132], [189, 223, 38]] as const;

export class SearchView {
  readonly element: HTMLElement;
  private readonly playButton = createButton("⏸", "", () => this.togglePlaying(), "Pause");
  private readonly slider = createElement("input", { type: "range", min: "0", step: "1", "aria-label": "Step of the search" });
  private readonly readout = createElement("span", { class: "player-readout" });
  private readonly runList = createElement("div", { class: "search-runs" });
  private readonly note = createElement("div", { class: "search-note", hidden: "" });
  private canvases: { canvas: HTMLCanvasElement; title: HTMLElement }[] = [];
  /** What the person sees: ahead of the search while they draw. */
  private rows: string[];
  private step = 0;
  private isPlaying = true;
  private brush: string | null = null;
  /** Where the point that the person drags is now. */
  private draggedPoint: PlanePoint | null = null;
  private lastTick = 0;
  private frame = 0;

  constructor(private search: SearchDescription, private readonly editor: MapEditor) {
    this.rows = search.rows;
    this.slider.addEventListener("input", () => {
      this.isPlaying = false;
      this.showStep(Number(this.slider.value));
    });
    const replay = createButton("⏮", "", () => {
      this.isPlaying = true;
      this.showStep(0);
    }, "Play from the start");
    this.element = createElement("div", { class: "plot search" }, this.runList,
      this.note, createElement("div", { class: "player" }, replay, this.playButton, this.slider, this.readout));
    this.buildCanvases();
    this.showStep(0);
    this.frame = requestAnimationFrame((now) => this.advanceFrame(now));
    // The cell joins the notebook after this constructor.
    queueMicrotask(() => this.explainEditing());
  }

  /** The answer to a change of the map: the finished search, without a replay. */
  updateSearch(search: SearchDescription): void {
    const hasSameRuns = search.runs.length === this.search.runs.length;
    this.search = search;
    if (this.brush === null) this.rows = search.rows;
    if (!hasSameRuns) this.buildCanvases();
    this.isPlaying = false;
    this.showStep(this.countSteps());
    this.explainEditing();
  }

  private explainEditing(): void {
    const canDrag = this.listHandles().some((point) => this.editor.canMoveMapPoint(point));
    const canDraw = this.editor.canEditMap(this.rows);
    this.note.textContent = canDraw ? "Draw or erase walls with the mouse. Drag S or G to move them." : "Drag S, G or a corner.";
    this.note.hidden = !canDraw && !canDrag;
  }

  /** The start, the goal, and the corners of the obstacles of a grid_map. */
  private listHandles(): PlanePoint[] {
    if (this.search.outlines.length === 0 && this.editor.canEditMap(this.search.rows)) return [];
    const cells = this.search.rows.join("");
    const ends = [cells.indexOf("S"), cells.indexOf("G")].map((cell): PlanePoint => [
      (cell % this.search.width) + 1, this.search.height - Math.floor(cell / this.search.width),
    ]);
    return [...ends, ...this.search.outlines.flatMap((outline) => outline.points)];
  }

  private findHandleAt(canvas: HTMLCanvasElement, event: PointerEvent): PlanePoint | null {
    const at = this.readMapPoint(canvas, event);
    const measure = (point: PlanePoint) => Math.hypot(point[0] - at[0], point[1] - at[1]);
    const reach = Math.max(0.6, (10 * this.search.width) / canvas.getBoundingClientRect().width);
    return this.listHandles()
      .filter((point) => measure(point) <= reach && this.editor.canMoveMapPoint(point))
      .sort((left, right) => measure(left) - measure(right))[0] ?? null;
  }

  private readMapPoint(canvas: HTMLCanvasElement, event: PointerEvent): PlanePoint {
    const box = canvas.getBoundingClientRect();
    return [
      ((event.clientX - box.left) / box.width) * this.search.width + 0.5,
      this.search.height + 0.5 - ((event.clientY - box.top) / box.height) * this.search.height,
    ];
  }

  /** To the nearest cell of the map. */
  private dragPoint(canvas: HTMLCanvasElement, event: PointerEvent): void {
    const from = this.draggedPoint;
    if (!from) return;
    const [x, y] = this.readMapPoint(canvas, event);
    const to: PlanePoint = [clampToRange(Math.round(x), this.search.width), clampToRange(Math.round(y), this.search.height)];
    if (to[0] === from[0] && to[1] === from[1]) return;
    // Two points in one place would stay together from then on.
    if (this.listHandles().some((point) => point[0] === to[0] && point[1] === to[1])) return;
    this.draggedPoint = to;
    this.editor.moveMapPoint(from, to);
  }

  stopPlot(): void {
    cancelAnimationFrame(this.frame);
  }

  freezePlot(): void {
    this.isPlaying = false;
    this.updateControls();
  }

  private countSteps(): number {
    return Math.max(...this.search.runs.map((run) => run.order.length));
  }

  private buildCanvases(): void {
    this.canvases = this.search.runs.map((run) => {
      const canvas = createElement("canvas", { class: "search-canvas", role: "img", "aria-label": `Search with ${run.name}` });
      this.listenToBrush(canvas);
      return { canvas, title: createElement("div", { class: "search-title" }) };
    });
    this.runList.replaceChildren(...this.canvases.map(({ canvas, title }) => createElement("div", { class: "search-run" }, title, canvas)));
  }

  private listenToBrush(canvas: HTMLCanvasElement): void {
    canvas.addEventListener("pointerdown", (event) => {
      if (event.button !== 0) return;
      const handle = this.findHandleAt(canvas, event);
      if (handle) {
        this.draggedPoint = handle;
        canvas.setPointerCapture(event.pointerId);
        return event.preventDefault();
      }
      const cell = this.findCellAt(canvas, event);
      if (!cell || !this.editor.canEditMap(this.rows)) return;
      const current = this.rows[cell.row]?.[cell.column];
      this.brush = current === "S" || current === "G" ? current : current === "#" ? "." : "#";
      canvas.setPointerCapture(event.pointerId);
      this.paintCell(cell);
      event.preventDefault();
    });
    canvas.addEventListener("pointermove", (event) => {
      this.dragPoint(canvas, event);
      if (event.buttons === 0) canvas.style.cursor = this.findHandleAt(canvas, event) ? "grab" : "";
      const cell = this.brush && this.findCellAt(canvas, event);
      if (cell) this.paintCell(cell);
    });
    for (const name of ["pointerup", "pointercancel"] as const) {
      canvas.addEventListener(name, () => {
        this.brush = null;
        this.draggedPoint = null;
      });
    }
  }

  private findCellAt(canvas: HTMLCanvasElement, event: PointerEvent): { row: number; column: number } | null {
    const box = canvas.getBoundingClientRect();
    const column = Math.floor(((event.clientX - box.left) / box.width) * this.search.width);
    const row = Math.floor(((event.clientY - box.top) / box.height) * this.search.height);
    return column >= 0 && row >= 0 && column < this.search.width && row < this.search.height ? { row, column } : null;
  }

  private paintCell({ row, column }: { row: number; column: number }): void {
    if (this.brush === null || this.rows[row]?.[column] === this.brush) return;
    const painted = paintMapCell(this.rows, row, column, this.brush);
    if (painted === this.rows) return;
    const before = this.rows;
    this.rows = painted;
    this.drawRuns();
    this.editor.editMap(before, painted);
  }

  private togglePlaying(): void {
    this.isPlaying = !this.isPlaying;
    this.showStep(this.isPlaying && this.step >= this.countSteps() ? 0 : this.step);
  }

  private showStep(step: number): void {
    const last = this.countSteps();
    this.step = Math.min(step, last);
    if (this.step >= last) this.isPlaying = false;
    this.updateControls();
    this.drawRuns();
  }

  private updateControls(): void {
    const last = this.countSteps();
    this.playButton.textContent = this.isPlaying ? "⏸" : "▶";
    this.playButton.title = this.playButton.ariaLabel = this.isPlaying ? "Pause" : "Play";
    this.slider.max = String(last);
    this.slider.value = String(Math.floor(this.step));
    this.readout.textContent = `${Math.floor(this.step)} / ${last}`;
  }

  private advanceFrame(now: number): void {
    const seconds = this.lastTick === 0 ? 0 : Math.min(0.1, (now - this.lastTick) / 1000);
    this.lastTick = now;
    if (this.isPlaying && this.element.isConnected) {
      this.showStep(this.step + seconds * Math.max(SLOWEST_STEPS_PER_SECOND, this.countSteps() / PLAY_SECONDS));
    }
    this.frame = requestAnimationFrame((next) => this.advanceFrame(next));
  }

  private drawRuns(): void {
    const farthest = Math.max(1, ...this.search.runs.flatMap((run) => run.distances));
    this.search.runs.forEach((run, index) => {
      const view = this.canvases[index];
      if (!view) return;
      const shown = Math.min(Math.floor(this.step), run.order.length);
      const isDone = shown >= run.order.length;
      const ending = run.path.length === 0 ? "no way to G" : `cost ${run.cost}`;
      view.title.replaceChildren(createElement("strong", {}, run.name), ` explored ${shown}${isDone ? `, ${ending}` : ""}`);
      this.drawRun(view.canvas, run, shown, farthest);
    });
  }

  private drawRun(canvas: HTMLCanvasElement, run: SearchRun, shown: number, farthest: number): void {
    const { width, height } = this.search;
    const context = canvas.getContext("2d");
    if (!context) return;
    if (canvas.width !== width * CELL_SIZE || canvas.height !== height * CELL_SIZE) {
      canvas.width = width * CELL_SIZE;
      canvas.height = height * CELL_SIZE;
      canvas.style.maxWidth = `${width * CELL_SIZE}px`;
    }
    const fillCell = (cell: number, color: string) => {
      context.fillStyle = color;
      context.fillRect((cell % width) * CELL_SIZE + 1, Math.floor(cell / width) * CELL_SIZE + 1, CELL_SIZE - 2, CELL_SIZE - 2);
    };
    context.fillStyle = plotTheme.mapLine;
    context.fillRect(0, 0, canvas.width, canvas.height);
    const characters = this.rows.join("");
    for (let cell = 0; cell < characters.length; cell += 1) fillCell(cell, characters[cell] === "#" ? plotTheme.mapWall : plotTheme.mapFree);
    for (let index = 0; index < shown; index += 1) {
      const cell = run.order[index]!;
      if (characters[cell] !== "#") fillCell(cell, pickDistanceColor((run.distances[index] ?? 0) / farthest));
    }
    for (const outline of this.search.outlines) this.drawOutline(context, outline);
    if (shown >= run.order.length) this.drawPath(context, run.path);
    context.textAlign = "center";
    context.textBaseline = "middle";
    for (let cell = 0; cell < characters.length; cell += 1) {
      const character = characters[cell]!;
      if (!/[SG2-9]/.test(character)) continue;
      const isMarker = character === "S" || character === "G";
      const [x, y] = this.locateCell(cell);
      if (isMarker) {
        context.fillStyle = character === "S" ? "#338ced" : "#e76624";
        context.beginPath();
        context.arc(x, y, CELL_SIZE * 0.42, 0, 2 * Math.PI);
        context.fill();
      }
      context.fillStyle = isMarker ? "#fff" : plotTheme.mapText;
      context.font = `${isMarker ? "bold 16px" : "13px"} ui-monospace, Menlo, monospace`;
      context.fillText(character, x, y + 1);
    }
  }

  private drawPath(context: CanvasRenderingContext2D, path: number[]): void {
    context.lineJoin = context.lineCap = "round";
    for (const [color, lineWidth] of [[plotTheme.mapLine, 9], [plotTheme.mapPath, 5]] as [string, number][]) {
      context.strokeStyle = color;
      context.lineWidth = lineWidth;
      context.beginPath();
      path.forEach((cell) => context.lineTo(...this.locateCell(cell)));
      context.stroke();
    }
  }

  private drawOutline(context: CanvasRenderingContext2D, { kind, points, radius, cost }: MapOutline): void {
    const places = points.map(([x, y]): [number, number] => [(x - 0.5) * CELL_SIZE, (this.search.height + 0.5 - y) * CELL_SIZE]);
    const [first] = places;
    if (!first) return;
    context.strokeStyle = context.fillStyle = cost === 0 ? plotTheme.mapText : "#d28e05";
    context.lineWidth = 2;
    context.beginPath();
    if (kind === "circle") context.arc(...first, radius * CELL_SIZE, 0, 2 * Math.PI);
    else for (const place of places) context.lineTo(...place);
    if (kind === "polygon") context.closePath();
    context.stroke();
    for (const place of places) {
      context.beginPath();
      context.arc(...place, 5, 0, 2 * Math.PI);
      context.fill();
    }
  }

  private locateCell(cell: number): [number, number] {
    return [((cell % this.search.width) + 0.5) * CELL_SIZE, (Math.floor(cell / this.search.width) + 0.5) * CELL_SIZE];
  }
}

function clampToRange(value: number, end: number): number {
  return Math.min(end, Math.max(1, value));
}

/** From violet, near, to yellow, far. */
function pickDistanceColor(share: number): string {
  const position = Math.min(0.9999, Math.max(0, share)) * (DISTANCE_COLORS.length - 1);
  const from = DISTANCE_COLORS[Math.floor(position)]!;
  const to = DISTANCE_COLORS[Math.floor(position) + 1]!;
  return `rgb(${from.map((value, index) => Math.round(value + (to[index]! - value) * (position % 1))).join(",")})`;
}
