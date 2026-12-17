import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { CellError, CellResult, EngineSession, Output } from "../engine/engine_client.ts";
import { createFormulaView } from "../formulas/formula_view.ts";
import { createPlotView } from "../plots/plot_view.ts";
import { createImageView, createSoundView } from "./media_view.ts";
import { SourceInput } from "./source_input.ts";

export interface CellActions {
  /** Runs the notebook again, with this cell changed. */
  changeCell(cell: CellView, source: string): void;
  removeCell(cell: CellView): void;
  /** Adds a new cell at the end and runs it. */
  addCell(source: string): void;
}

export class CellView {
  readonly element: HTMLElement;
  private readonly input: SourceInput;
  private readonly outputs = createElement("div", { class: "outputs", "aria-live": "polite" });
  private stopPlots: (() => void)[] = [];

  constructor(public source: string, private readonly actions: CellActions) {
    this.input = new SourceInput(source, "Code of this cell", {
      runSource: (changed) => actions.changeCell(this, changed),
      leaveInput: () => this.input.setSource(this.source),
    });
    this.input.element.append(createButton("×", "cell-remove", () => actions.removeCell(this), "Remove this cell"));
    this.element = createElement("div", { class: "cell" }, this.input.element, this.outputs);
  }

  changeSource(source: string): void {
    this.source = source;
    this.input.setSource(source);
  }

  insertNewLine(): void {
    this.input.insertNewLine();
  }

  /** Keeps the old results, dimmed, until the new ones arrive. */
  markWaiting(isWaiting: boolean): void {
    this.element.classList.toggle("waiting", isWaiting);
  }

  showResult(result: CellResult, session: EngineSession): void {
    this.clearOutputs();
    this.outputs.append(...result.outputs.map((output) => this.createOutputView(output, session)));
    if (result.error) this.outputs.append(this.createErrorView(result.error));
    this.markWaiting(false);
  }

  clearOutputs(): void {
    for (const stopPlot of this.stopPlots) stopPlot();
    this.stopPlots = [];
    this.outputs.replaceChildren();
  }

  private createOutputView(output: Output, session: EngineSession): HTMLElement {
    if (output.kind === "formula") return createFormulaView(output, (source) => this.actions.addCell(source));
    if (output.kind === "text") return createElement("div", { class: "output-text" }, output.text);
    if (output.kind === "image") return createImageView(output);
    if (output.kind === "sound") return createSoundView(output);
    const plot = createPlotView(output, session.createPlotSource(output.id));
    this.stopPlots.push(plot.stopPlot);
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
