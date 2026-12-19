import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { CellError, CellResult, EngineSession, Output } from "../engine/engine_client.ts";
import { createFormulaView } from "../formulas/formula_view.ts";
import { createPlotView, type PlotView } from "../plots/plot_view.ts";
import { createBitplotView } from "../automata/bitplot_view.ts";
import { createLifeView } from "../automata/life_view.ts";
import { createQuantumView } from "../quantum/quantum_view.ts";
import { createCircuitView } from "../circuits/circuit_view.ts";
import type { CellReport } from "../assistant/assistant_connection.ts";
import { takeElementPicture } from "../assistant/element_picture.ts";
import { createImageView, createSoundView } from "./media_view.ts";
import { SourceInput } from "./source_input.ts";

export interface CellActions {
  /** Runs the notebook again, with this cell changed. */
  changeCell(cell: CellView, source: string): void;
  removeCell(cell: CellView): void;
  /** Adds a new cell at the end and runs it. */
  addCell(source: string): void;
  openSymbolDoc(name: string): void;
}

export class CellView {
  readonly element: HTMLElement;
  private readonly input: SourceInput;
  private readonly outputs = createElement("div", { class: "outputs", "aria-live": "polite" });
  private plotViews: PlotView[] = [];
  private lastResult: CellResult | null = null;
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

  /** Keeps the old results, dimmed, until the new ones arrive. */
  markWaiting(isWaiting: boolean): void {
    // The session of the old results has ended, so an animation could not ask for points.
    if (isWaiting) this.lastResult = null;
    if (isWaiting) for (const plot of this.plotViews) plot.freezePlot();
    this.element.classList.toggle("waiting", isWaiting);
  }

  showResult(result: CellResult, session: EngineSession): void {
    this.clearOutputs();
    this.outputs.append(...result.outputs.map((output) => this.createOutputView(output, session)));
    if (result.error) this.outputs.append(this.createErrorView(result.error));
    this.markWaiting(false);
    this.lastResult = result;
  }

  clearOutputs(): void {
    for (const plot of this.plotViews) plot.stopPlot();
    this.plotViews = [];
    this.outputs.replaceChildren();
  }

  private createOutputView(output: Output, session: EngineSession): HTMLElement {
    if (output.kind === "formula") return createFormulaView(output, (source) => this.actions.addCell(source));
    if (output.kind === "text") return createElement("div", { class: "output-text" }, output.text);
    if (output.kind === "image") return createImageView(output);
    if (output.kind === "sound") return createSoundView(output);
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
