// A block of code on a docs page, cell by cell: the code of each cell with its results under it. The engine runs
// the code in the page and the notebook's views draw the results. The reader can edit the code and run it again.

import type { CellResult, EngineSession } from "../engine/engine_client.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { isTextSource, readTextSource } from "../text/text_source.ts";
import { renderRichTextInto } from "../text/text_view.ts";
import { createOutputView, OutputViewKind, READ_ONLY_OUTPUT_ACTIONS } from "../notebook/output_views.ts";

export class ExampleBlock {
  private plotViews: PlotView[] = [];
  private readonly cells: HTMLElement;
  private readonly editor = createElement("textarea", { class: "run-editor", spellcheck: "false", autocapitalize: "off", "aria-label": "Code of the example" });
  private readonly editButton: HTMLButtonElement;

  /** `element` is a .run block that the build wrote: a .run-cells that holds one .run-cell per cell. */
  constructor(private readonly element: HTMLElement, private readonly openSession: () => Promise<EngineSession>) {
    this.cells = element.querySelector<HTMLElement>(".run-cells")!;
    this.editButton = createButton("Edit", "run-button", () => this.toggleEditing(), "Edit the code, then run it");
    element.querySelector(".run-tools")?.prepend(this.editButton);
    this.editor.hidden = true;
    this.editor.addEventListener("keydown", (event) => {
      if (event.key === "Enter" && (event.metaKey || event.ctrlKey || event.shiftKey)) {
        event.preventDefault();
        void this.runEditedSource();
      }
    });
    this.cells.before(this.editor);
  }

  /** Runs every cell of the block, in order, and shows the results of each one under it. */
  async runCells(): Promise<void> {
    this.element.classList.add("running");
    for (const view of this.plotViews) view.stopPlot();
    this.plotViews = [];
    // After an error, the next cells miss what the failed one had to give.
    let hasFailed = false;
    try {
      const session = await this.openSession();
      for (const cell of this.cells.querySelectorAll<HTMLElement>(".run-cell")) {
        const outputs = cell.querySelector<HTMLElement>(".run-outputs");
        if (!outputs) continue;
        const result = hasFailed ? null : await session.runCell(readCellSource(cell), false);
        outputs.replaceChildren(...(result ? this.createResultElements(result, session) : []));
        if (result?.error) hasFailed = true;
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      this.cells.querySelectorAll(".run-waiting").forEach((waiting) => waiting.remove());
      this.cells.append(createErrorElement(`The engine did not run this example: ${message}`));
    } finally {
      this.element.classList.remove("running");
    }
  }

  private createResultElements(result: CellResult, session: EngineSession): HTMLElement[] {
    const elements = result.outputs.map((output) => {
      const created = createOutputView(output, session, READ_ONLY_OUTPUT_ACTIONS);
      if (created.kind !== OutputViewKind.Still) this.plotViews.push(created.view);
      return created.element;
    });
    if (result.error) elements.push(createErrorElement(result.error.message));
    return elements;
  }

  private toggleEditing(): void {
    if (!this.editor.hidden) return void this.runEditedSource();
    this.editor.value = [...this.cells.querySelectorAll<HTMLElement>(".run-cell")].map(readCellSource).join("\n\n");
    this.editor.rows = this.editor.value.split("\n").length + 1;
    this.showEditor(true);
    this.editor.focus();
  }

  /** The edited code takes the place of the cells: an empty line starts a new one. */
  private async runEditedSource(): Promise<void> {
    this.element.classList.add("running");
    try {
      const sources = await (await this.openSession()).splitIntoCells(this.editor.value);
      this.cells.replaceChildren(...sources.map(createCellElement));
      this.showEditor(false);
    } catch (error) {
      this.cells.append(createErrorElement(error instanceof Error ? error.message : String(error)));
    }
    await this.runCells();
  }

  private showEditor(isEditing: boolean): void {
    this.editor.hidden = !isEditing;
    this.cells.hidden = isEditing;
    this.editButton.textContent = isEditing ? "Run" : "Edit";
    const title = isEditing ? "Run the code" : "Edit the code, then run it";
    this.editButton.title = isEditing ? `${title} (Shift+Enter)` : title;
    this.editButton.setAttribute("aria-label", title);
  }
}

const readCellSource = (cell: HTMLElement) => cell.querySelector(".run-source")?.textContent ?? "";

const createErrorElement = (message: string) => createElement("div", { class: "error", role: "alert" }, message);

/** The same elements as renderCell of scripts/docs_site/html_pages.ts. */
function createCellElement(source: string): HTMLElement {
  if (!isTextSource(source)) {
    return createElement("div", { class: "run-cell" }, createElement("pre", { class: "run-source" }, source), createElement("div", { class: "run-outputs" }));
  }
  const text = createElement("div", { class: "text-view" });
  renderRichTextInto(text, readTextSource(source));
  return createElement("div", { class: "run-cell" }, createElement("pre", { class: "run-source", hidden: "" }, source), text);
}
