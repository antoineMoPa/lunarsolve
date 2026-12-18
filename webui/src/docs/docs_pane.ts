// The Docs pane: each function and symbol with its parameters. A click on a name in a cell,
// or in the list below, shows it. Its example runs as a new cell.

import type { SymbolDoc } from "../engine/engine_client.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";

/** The order of the groups in the list. Others come after them. Internal ones stay out of it. */
const GROUP_ORDER = ["Algebra", "Calculus", "Functions", "Integers", "Lists", "Matrices", "Complex", "Activations", "Signal", "Plots", "Language", "Constants", "Rules"];
const HIDDEN_GROUP = "Internal";

const rankGroup = (group: string) => {
  const rank = GROUP_ORDER.indexOf(group);
  return rank === -1 ? GROUP_ORDER.length : rank;
};

export class DocsPane {
  readonly element: HTMLElement;
  private readonly search: HTMLInputElement;
  private readonly detail = createElement("section", { class: "docs-detail", "aria-live": "polite" });
  private readonly index = createElement("div", { class: "docs-index" });
  private docs = new Map<string, SymbolDoc>();
  /** Asked before the docs arrived. */
  private waitingName: string | null = null;

  constructor(private readonly runExample: (source: string) => void) {
    this.search = createElement("input", {
      class: "docs-search", type: "search", placeholder: "Search functions", "aria-label": "Search functions",
      spellcheck: "false", autocapitalize: "off", autocomplete: "off",
    });
    this.search.addEventListener("input", () => this.renderIndex());
    this.detail.append(createElement("p", { class: "docs-note" }, "Loading the documentation…"));
    this.element = createElement("div", { class: "docs-pane" }, this.search, this.detail, this.index);
  }

  setDocs(docs: SymbolDoc[]): void {
    this.docs = new Map(docs.map((doc) => [doc.name, doc]));
    this.renderIndex();
    if (this.waitingName === null || !this.showSymbol(this.waitingName)) {
      this.detail.replaceChildren(createElement("p", { class: "docs-note" }, "Click a function in a cell, or below, to see its parameters."));
    }
    this.waitingName = null;
  }

  showLoadFailure(message: string): void {
    this.detail.replaceChildren(createElement("p", { class: "docs-note error" }, `The documentation did not load: ${message}`));
  }

  /** Returns false for a name without documentation. Before the docs arrive, it shows the name once they do. */
  showSymbol(name: string): boolean {
    if (this.docs.size === 0) {
      this.waitingName = name;
      return true;
    }
    const doc = this.docs.get(name);
    if (!doc) return false;
    this.detail.replaceChildren(...this.createDetail(doc));
    for (const chip of this.index.querySelectorAll<HTMLElement>(".docs-chip")) {
      chip.classList.toggle("selected", chip.dataset.name === name);
    }
    this.element.scrollTo({ top: 0 });
    return true;
  }

  private createDetail(doc: SymbolDoc): HTMLElement[] {
    const parts = [
      createElement("h3", { class: "docs-signature" }, doc.signature),
      createElement("p", { class: "docs-summary" }, doc.summary),
    ];
    if (doc.parameters.length > 0) {
      parts.push(createElement("table", { class: "docs-parameters" },
        createElement("tbody", {}, ...doc.parameters.map((parameter) => createElement("tr", {},
          createElement("th", { scope: "row" }, parameter.name),
          createElement("td", {}, parameter.text))))));
    }
    if (doc.example !== "") {
      const source = doc.example.split("; ").join("\n");
      parts.push(createElement("div", { class: "docs-example" },
        createElement("code", {}, source),
        createButton("Run", "button", () => this.runExample(source), "Run this example as a new cell")));
    }
    return parts;
  }

  private renderIndex(): void {
    const searched = this.search.value.trim().toLowerCase();
    const groups = new Map<string, SymbolDoc[]>();
    const listed = [...this.docs.values()]
      .filter((doc) => doc.group !== HIDDEN_GROUP)
      .sort((left, right) => rankGroup(left.group) - rankGroup(right.group));
    for (const doc of listed) {
      const matches = searched === "" || doc.name.toLowerCase().includes(searched) || doc.summary.toLowerCase().includes(searched);
      if (matches) groups.set(doc.group, [...(groups.get(doc.group) ?? []), doc]);
    }
    this.index.replaceChildren(...[...groups].map(([group, docs]) => createElement("div", { class: "docs-group" },
      createElement("h4", {}, group),
      createElement("div", { class: "docs-chips" }, ...docs.map((doc) => this.createChip(doc))))));
    if (groups.size === 0 && this.docs.size > 0) this.index.append(createElement("p", { class: "docs-note" }, "No function matches."));
  }

  private createChip(doc: SymbolDoc): HTMLButtonElement {
    // The summary is only a tooltip: the button's name stays the function's name.
    const chip = createButton(doc.name, "docs-chip", () => this.showSymbol(doc.name));
    chip.title = doc.summary;
    chip.dataset.name = doc.name;
    return chip;
  }
}
