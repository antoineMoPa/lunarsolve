// A block of code on a docs page, with its results under it. The engine runs the code in the page and the
// notebook's views draw the results. The reader can edit the code and run it again.

import type { EngineSession } from "../engine/engine_client.ts";
import type { PlotView } from "../plots/plot_view.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { createOutputView, OutputViewKind, READ_ONLY_OUTPUT_ACTIONS } from "../notebook/output_views.ts";

export class ExampleBlock {
  private plotViews: PlotView[] = [];
  private readonly sourceElement: HTMLElement;
  private readonly outputs: HTMLElement;
  private readonly editor = createElement("textarea", { class: "run-editor", spellcheck: "false", autocapitalize: "off", "aria-label": "Code of the example" });
  private readonly editButton: HTMLButtonElement;

  /** `element` is a .run block that the build wrote: a .run-source and a .run-outputs inside. */
  constructor(private readonly element: HTMLElement, private readonly openSession: () => Promise<EngineSession>) {
    this.sourceElement = element.querySelector<HTMLElement>(".run-source")!;
    this.outputs = element.querySelector<HTMLElement>(".run-outputs")!;
    this.editButton = createButton("Edit", "run-button", () => this.toggleEditing(), "Edit the code, then run it");
    element.querySelector(".run-tools")?.prepend(this.editButton);
    this.editor.hidden = true;
    this.editor.addEventListener("keydown", (event) => {
      if (event.key === "Enter" && (event.metaKey || event.ctrlKey || event.shiftKey)) {
        event.preventDefault();
        void this.runSource(this.editor.value);
      }
    });
    this.sourceElement.after(this.editor);
  }

  get source(): string {
    return this.editor.hidden ? (this.sourceElement.textContent ?? "") : this.editor.value;
  }

  /** Runs every cell of the source, in order, and shows the outputs of all of them. */
  async runSource(source = this.source): Promise<void> {
    this.element.classList.add("running");
    try {
      const session = await this.openSession();
      const cells = await session.splitIntoCells(source);
      const elements: HTMLElement[] = [];
      const views: PlotView[] = [];
      for (const cell of cells) {
        const result = await session.runCell(cell, false);
        if (!result) continue;
        for (const output of result.outputs) {
          const created = createOutputView(output, session, READ_ONLY_OUTPUT_ACTIONS);
          if (created.kind !== OutputViewKind.Still) views.push(created.view);
          elements.push(created.element);
        }
        if (result.error) {
          elements.push(createElement("div", { class: "error", role: "alert" }, result.error.message));
          break;
        }
      }
      this.replaceOutputs(elements, views);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      this.replaceOutputs([createElement("div", { class: "error", role: "alert" }, `The engine did not run this example: ${message}`)], []);
    } finally {
      this.element.classList.remove("running");
    }
  }

  private replaceOutputs(elements: HTMLElement[], views: PlotView[]): void {
    for (const view of this.plotViews) view.stopPlot();
    this.plotViews = views;
    this.outputs.style.minHeight = "";
    this.outputs.replaceChildren(...elements);
  }

  private toggleEditing(): void {
    const isEditing = this.editor.hidden;
    if (isEditing) {
      this.editor.value = this.sourceElement.textContent ?? "";
      this.editor.rows = this.editor.value.split("\n").length + 1;
      this.editButton.textContent = "Run";
      this.editButton.title = "Run the code (Shift+Enter)";
      this.editButton.setAttribute("aria-label", "Run the code");
      this.sourceElement.hidden = true;
      this.editor.hidden = false;
      this.editor.focus();
      return;
    }
    void this.runSource(this.editor.value);
  }
}
