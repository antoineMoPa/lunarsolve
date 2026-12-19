import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { CellError, CellResult, EngineSession, Output, PlanePoint } from "../engine/engine_client.ts";
import { createFormulaView } from "../formulas/formula_view.ts";
import { createPlotView, type PlotView } from "../plots/plot_view.ts";
import { createBitplotView } from "../automata/bitplot_view.ts";
import { createLifeView } from "../automata/life_view.ts";
import { createQuantumView } from "../quantum/quantum_view.ts";
import { createCircuitView } from "../circuits/circuit_view.ts";
import type { CellReport } from "../assistant/assistant_connection.ts";
import { takeElementPicture } from "../assistant/element_picture.ts";
import { createGeometryView, type GeometryView } from "../geometry/geometry_view.ts";
import { rewritePointLiteral, type PointLiteral, type PointMove } from "../geometry/point_literal.ts";
import { createImageView, createSoundView } from "./media_view.ts";
import { SourceInput } from "./source_input.ts";

export interface CellActions {
  /** Runs the notebook again, with this cell changed. */
  changeCell(cell: CellView, source: string): void;
  removeCell(cell: CellView): void;
  /** Adds a new cell at the end and runs it. */
  addCell(source: string): void;
  openSymbolDoc(name: string): void;
  /** True when a cell up to this one gives the point as two plain numbers, which are `at`. */
  canMovePoint(cell: CellView, name: string, at: PlanePoint): boolean;
  movePoint(cell: CellView, name: string, move: PointMove): Promise<void>;
}

export class CellView {
  readonly element: HTMLElement;
  private readonly input: SourceInput;
  private readonly outputs = createElement("div", { class: "outputs", "aria-live": "polite" });
  private plotViews: PlotView[] = [];
  /** By their position among the outputs. */
  private geometryViews = new Map<number, GeometryView>();
  private lastResult: CellResult | null = null;
  /** What the page shows, also while a new result is on its way. */
  private shownResult: CellResult | null = null;
  private readonly assistantMark = createElement("span", { class: "assistant-mark", title: "An AI assistant wrote this cell", hidden: "" }, "AI");
  /** The assistant names cells by id: a position would change when a cell above goes away. */
  readonly id = Math.random().toString(36).slice(2, 8);

  constructor(public source: string, private readonly actions: CellActions) {
    this.input = new SourceInput(source, "Code of this cell", {
      runSource: (changed) => actions.changeCell(this, changed),
      leaveInput: () => this.input.setSource(this.source),
      openSymbolDoc: (name) => actions.openSymbolDoc(name),
    });
    this.input.element.append(this.assistantMark, createButton("×", "cell-remove", () => actions.removeCell(this), "Remove this cell"));
    this.element = createElement("div", { class: "cell" }, this.input.element, this.outputs);
  }

  changeSource(source: string): void {
    this.source = source;
    this.input.setSource(source);
  }

  /** The height on the screen of the picture where the person moves a point. */
  measureMovingPictureTop(): number | null {
    const moving = [...this.geometryViews.values()].find((view) => view.isMovingPoint);
    return moving?.element.querySelector(".plot-stage")?.getBoundingClientRect().top ?? null;
  }

  movePointLiteral(literal: PointLiteral, move: PointMove): void {
    const draft = this.input.getSource();
    const isEdited = draft !== this.source;
    this.source = rewritePointLiteral(this.source, literal, move);
    // Text that the person has not run yet stays.
    if (!isEdited) this.input.setSource(this.source);
  }

  markFromAssistant(): void {
    this.assistantMark.hidden = false;
  }

  reportCell(): CellReport {
    return { id: this.id, source: this.source, result: this.lastResult };
  }

  takePicture(): Promise<string> {
    return takeElementPicture(this.outputs);
  }

  insertNewLine(): void {
    this.input.insertNewLine();
  }

  /** Keeps the old results, dimmed, until the new ones arrive. While a point moves they would only blink. */
  markWaiting(isWaiting: boolean, isMovingPoint = false): void {
    // The session of the old results has ended, so an animation could not ask for points.
    if (isWaiting) this.lastResult = null;
    if (isWaiting && !(isMovingPoint && this.canKeepOutputs())) for (const plot of this.plotViews) plot.freezePlot();
    if (!isMovingPoint) this.element.classList.toggle("waiting", isWaiting);
  }

  showResult(result: CellResult, session: EngineSession, isMovingPoint = false): void {
    const isSame = isMovingPoint && this.canKeepOutputs() && JSON.stringify(result) === JSON.stringify(this.shownResult);
    if (!isSame) this.replaceOutputs(result, session, isMovingPoint);
    this.markWaiting(false);
    this.lastResult = result;
    this.shownResult = result;
  }

  /** Plots ask their session for points, and each run has a new session. */
  private canKeepOutputs(): boolean {
    return this.shownResult !== null && !this.shownResult.outputs.some((output) => output.kind === "plot");
  }

  /** Geometry pictures stay in place and change, because one of them may hold the pointer. */
  private replaceOutputs(result: CellResult, session: EngineSession, isMovingPoint: boolean): void {
    const oldGeometry = this.geometryViews;
    this.geometryViews = new Map();
    const oldPlots = this.plotViews;
    this.plotViews = [];
    const elements = result.outputs.map((output, index) => {
      const old = oldGeometry.get(index);
      if (output.kind !== "geometry" || !old) return this.createOutputView(output, index, session);
      old.updatePicture(output);
      return this.keepGeometryView(old, index);
    });
    // With a point at a bad place, the program can stop before the picture: the old one lets the person move it back.
    if (isMovingPoint && result.error) {
      for (const [index, old] of oldGeometry) {
        if (index < result.outputs.length) continue;
        old.markOutdated();
        elements.push(this.keepGeometryView(old, index));
      }
    }
    if (result.error) elements.push(this.createErrorView(result.error));
    for (const plot of oldPlots) if (!this.plotViews.includes(plot)) plot.stopPlot();
    replaceChildrenInPlace(this.outputs, elements);
  }

  private keepGeometryView(view: GeometryView, index: number): HTMLElement {
    this.geometryViews.set(index, view);
    this.plotViews.push(view);
    return view.element;
  }

  clearOutputs(): void {
    for (const plot of this.plotViews) plot.stopPlot();
    this.plotViews = [];
    this.geometryViews.clear();
    this.shownResult = null;
    this.outputs.replaceChildren();
  }

  private createOutputView(output: Output, index: number, session: EngineSession): HTMLElement {
    if (output.kind === "formula") return createFormulaView(output, (source) => this.actions.addCell(source));
    if (output.kind === "text") return createElement("div", { class: "output-text" }, output.text);
    if (output.kind === "image") return createImageView(output);
    if (output.kind === "sound") return createSoundView(output);
    if (output.kind === "geometry") {
      return this.keepGeometryView(createGeometryView(output, {
        canMovePoint: (name, at) => this.actions.canMovePoint(this, name, at),
        movePoint: (name, move) => this.actions.movePoint(this, name, move),
      }), index);
    }
    if (output.kind === "life" || output.kind === "bitplot" || output.kind === "quantum" || output.kind === "schematic" || output.kind === "scope" || output.kind === "bode") {
      const view = output.kind === "life" ? createLifeView(output)
        : output.kind === "bitplot" ? createBitplotView(output)
        : output.kind === "quantum" ? createQuantumView(output) : createCircuitView(output);
      this.plotViews.push(view);
      return view.element;
    }
    const plot = createPlotView(output, session.createPlotSource(output.id));
    this.plotViews.push(plot);
    return plot.element;
  }

  private createErrorView(error: CellError): HTMLElement {
    const name = error.undefinedName;
    const fix = name && createButton(`unknown ${name}`, "button", () => {
      this.actions.changeCell(this, `unknown ${name}\n${this.source}`);
    }, `Calculate with ${name} as an unknown`);
    return createElement("div", { class: "error", role: "alert" }, error.message, fix || null);
  }
}

/** Elements that stay are never detached: that would end a drag on them. They must keep their order. */
function replaceChildrenInPlace(parent: HTMLElement, children: HTMLElement[]): void {
  for (const child of [...parent.children]) if (!children.includes(child as HTMLElement)) child.remove();
  children.forEach((child, index) => {
    if (parent.children[index] !== child) parent.insertBefore(child, parent.children[index] ?? null);
  });
}
