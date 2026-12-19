import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { CellError, CellResult, EngineSession, Output, PlanePoint } from "../engine/engine_client.ts";
import { createFormulaView } from "../formulas/formula_view.ts";
import { BarView } from "../plots/bar_view.ts";
import { createPlotView, type PlotView } from "../plots/plot_view.ts";
import { createBitplotView } from "../automata/bitplot_view.ts";
import { createLifeView } from "../automata/life_view.ts";
import { createQuantumView } from "../quantum/quantum_view.ts";
import { createCircuitView } from "../circuits/circuit_view.ts";
import type { CellReport } from "../assistant/assistant_connection.ts";
import { takeElementPicture } from "../assistant/element_picture.ts";
import { createGeometryView, type GeometryView } from "../geometry/geometry_view.ts";
import { rewritePointLiteral, type PointLiteral, type PointMove } from "../geometry/point_literal.ts";
import { SearchView } from "../search/search_view.ts";
import { SliderPanel } from "../sliders/slider_panel.ts";
import { isTextSource, readTextSource, writeTextSource } from "../text/text_source.ts";
import { renderRichTextInto } from "../text/text_view.ts";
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
  /** Changes a slider of this cell, and runs the notebook. */
  moveSlider(cell: CellView, name: string, value: string): void;
  /** True when a cell up to this one holds these rows as texts. */
  canEditMap(cell: CellView, rows: string[]): boolean;
  editMap(cell: CellView, from: string[], to: string[]): void;
  canMoveMapPoint(cell: CellView, point: PlanePoint): boolean;
  moveMapPoint(cell: CellView, from: PlanePoint, to: PlanePoint): void;
}

export class CellView {
  readonly element: HTMLElement;
  private readonly input: SourceInput;
  /** What a text cell shows until the person edits it. */
  private readonly textView = createElement("div", { class: "text-view", tabindex: "0", title: "Click to edit" });
  private readonly outputs = createElement("div", { class: "outputs", "aria-live": "polite" });
  private plotViews: PlotView[] = [];
  /** By their position among the outputs. */
  private geometryViews = new Map<number, GeometryView>();
  /** Views that can show a new result in their place, by their position among the outputs. */
  private liveViews = new Map<number, PlotView>();
  private readonly sliders: SliderPanel;
  private lastResult: CellResult | null = null;
  /** What the page shows, also while a new result is on its way. */
  private shownResult: CellResult | null = null;
  private readonly assistantMark = createElement("span", { class: "assistant-mark", title: "An AI assistant wrote this cell", hidden: "" }, "AI");
  /** The assistant names cells by id: a position would change when a cell above goes away. */
  readonly id = Math.random().toString(36).slice(2, 8);

  constructor(public source: string, private readonly actions: CellActions) {
    this.input = new SourceInput("", "Code of this cell", {
      runSource: () => {
        const changed = this.readDraft();
        this.stopEditingText();
        actions.changeCell(this, changed);
      },
      leaveInput: () => {
        this.showSourceInInput();
        this.stopEditingText();
      },
      openSymbolDoc: (name) => actions.openSymbolDoc(name),
    });
    this.input.element.append(this.assistantMark, createButton("×", "cell-remove", () => actions.removeCell(this), "Remove this cell"));
    this.sliders = new SliderPanel((name, value) => actions.moveSlider(this, name, value));
    this.input.element.prepend(this.textView);
    this.element = createElement("div", { class: "cell" }, this.input.element, this.sliders.element, this.outputs);
    this.listenToTextEdits();
    this.changeSource(source);
  }

  /** A text cell holds only comments: see text_source.ts. */
  get isText(): boolean {
    return isTextSource(this.source);
  }

  private listenToTextEdits(): void {
    this.textView.addEventListener("click", (event) => {
      const isSelecting = getSelection()?.isCollapsed === false;
      if (!isSelecting && !(event.target as HTMLElement).closest("a")) this.editText();
    });
    this.textView.addEventListener("keydown", (event) => {
      if (event.key !== "Enter" || event.target !== this.textView) return;
      event.preventDefault();
      this.editText();
    });
    // Leaving the input keeps the changes.
    this.input.element.addEventListener("focusout", (event) => {
      const staysInside = this.input.element.contains(event.relatedTarget as Node | null);
      if (staysInside || !this.element.classList.contains("editing")) return;
      const changed = this.readDraft();
      this.stopEditingText();
      if (changed === "") this.showSourceInInput();
      else if (changed !== this.source) this.actions.changeCell(this, changed);
    });
  }

  private editText(): void {
    this.element.classList.add("editing");
    // Its height was unknown while it was hidden.
    this.showSourceInInput();
    this.input.focusEnd();
  }

  private stopEditingText(): void {
    this.element.classList.remove("editing");
  }

  /** The source that the input holds now. */
  private readDraft(): string {
    return this.isText ? writeTextSource(this.input.getSource()) : this.input.getSource();
  }

  private showSourceInInput(): void {
    this.input.setSource(this.isText ? readTextSource(this.source) : this.source);
  }

  changeSource(source: string): void {
    this.source = source;
    const { isText } = this;
    this.element.classList.toggle("text-cell", isText);
    this.textView.hidden = !isText;
    this.showSourceInInput();
    this.input.setWritingText(isText);
    if (isText) renderRichTextInto(this.textView, readTextSource(source));
    this.sliders.showSource(source);
  }

  /** The height on the screen of the picture where the person moves a point. */
  measureMovingPictureTop(): number | null {
    const moving = [...this.geometryViews.values()].find((view) => view.isMovingPoint);
    return moving?.element.querySelector(".plot-stage")?.getBoundingClientRect().top ?? null;
  }

  movePointLiteral(literal: PointLiteral, move: PointMove): void {
    this.rewriteSource(rewritePointLiteral(this.source, literal, move));
  }

  /** A change by the mouse, not in the text. */
  rewriteSource(source: string): void {
    const isEdited = this.input.getSource() !== this.source;
    this.source = source;
    this.sliders.showSource(source);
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
    return takeElementPicture(this.isText ? this.textView : this.outputs);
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
    const oldLive = this.liveViews;
    this.liveViews = new Map();
    this.plotViews = [];
    const elements = result.outputs.map((output, index) => {
      const live = isMovingPoint ? oldLive.get(index) : undefined;
      if (live?.updateOutput?.(output, session)) return this.keepLiveView(live, index);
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

  private keepLiveView(view: PlotView, index: number): HTMLElement {
    this.liveViews.set(index, view);
    this.plotViews.push(view);
    return view.element;
  }

  clearOutputs(): void {
    for (const plot of this.plotViews) plot.stopPlot();
    this.plotViews = [];
    this.geometryViews.clear();
    this.liveViews.clear();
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
    if (output.kind === "bars") {
      const view = new BarView(output);
      return this.keepLiveView({
        element: view.element,
        stopPlot: () => view.stopPlot(),
        freezePlot: () => undefined,
        updateOutput: (next) => {
          if (next.kind !== "bars") return false;
          view.updateBars(next);
          return true;
        },
      }, index);
    }
    if (output.kind === "search") {
      const view = new SearchView(output, {
        canEditMap: (rows) => this.actions.canEditMap(this, rows),
        editMap: (from, to) => this.actions.editMap(this, from, to),
        canMoveMapPoint: (point) => this.actions.canMoveMapPoint(this, point),
        moveMapPoint: (from, to) => this.actions.moveMapPoint(this, from, to),
      });
      return this.keepLiveView({
        element: view.element,
        stopPlot: () => view.stopPlot(),
        freezePlot: () => view.freezePlot(),
        updateOutput: (next) => {
          if (next.kind !== "search") return false;
          view.updateSearch(next);
          return true;
        },
      }, index);
    }
    return this.keepLiveView(createPlotView(output, session.createPlotSource(output.id)), index);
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
