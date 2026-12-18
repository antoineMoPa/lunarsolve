// The text box of a cell. Enter runs it, Shift+Enter adds a line.

import { findNameAtPosition } from "../docs/word_at_position.ts";
import { createElement } from "../shared/dom_helpers.ts";

export interface SourceInputActions {
  runSource(source: string): void;
  /** Escape. */
  leaveInput?(): void;
  /** Up on the first line and down on the last one. Returns the text to show, if any. */
  recallSource?(direction: -1 | 1, current: string): string | null;
  /** A click put the caret on this name. */
  openSymbolDoc?(name: string): void;
}

export class SourceInput {
  readonly element: HTMLElement;
  private readonly box: HTMLTextAreaElement;

  constructor(source: string, label: string, private readonly actions: SourceInputActions) {
    this.box = createElement("textarea", {
      class: "source-input", rows: "1", spellcheck: "false", autocapitalize: "off", autocomplete: "off", "aria-label": label,
    });
    this.element = createElement("div", { class: "source-box" }, this.box);
    this.box.addEventListener("input", () => this.fitHeight());
    this.box.addEventListener("keydown", (event) => this.handleKey(event));
    this.box.addEventListener("click", () => this.openDocOfClickedName());
    this.setSource(source);
  }

  getSource(): string {
    return this.box.value;
  }

  setSource(source: string): void {
    this.box.value = source;
    this.fitHeight();
  }

  setPlaceholder(text: string): void {
    this.box.placeholder = text;
  }

  focusEnd(): void {
    this.box.focus();
    this.box.setSelectionRange(this.box.value.length, this.box.value.length);
  }

  insertNewLine(): void {
    this.insertText("\n");
  }

  private openDocOfClickedName(): void {
    const { value, selectionStart, selectionEnd } = this.box;
    if (selectionStart !== selectionEnd || !this.actions.openSymbolDoc) return;
    const name = findNameAtPosition(value, selectionStart);
    if (name !== null) this.actions.openSymbolDoc(name);
  }

  private fitHeight(): void {
    this.box.rows = this.box.value.split("\n").length;
    // Long lines wrap, which the row count does not know.
    this.box.style.height = "auto";
    if (this.box.scrollHeight > this.box.clientHeight) this.box.style.height = `${this.box.scrollHeight}px`;
  }

  private insertText(text: string): void {
    this.box.setRangeText(text, this.box.selectionStart, this.box.selectionEnd, "end");
    this.fitHeight();
  }

  private handleKey(event: KeyboardEvent): void {
    if (event.isComposing) return;
    if (event.key === "Enter" && !event.shiftKey && !event.altKey) {
      event.preventDefault();
      this.actions.runSource(this.box.value);
    } else if (event.key === "Enter" && event.altKey) {
      event.preventDefault();
      this.insertText("\n");
    } else if (event.key === "Escape") {
      this.actions.leaveInput?.();
    } else if ((event.key === "ArrowUp" || event.key === "ArrowDown") && !event.shiftKey && !event.metaKey && !event.altKey) {
      this.recallSourceAtEdge(event);
    }
  }

  private recallSourceAtEdge(event: KeyboardEvent): void {
    const { value, selectionStart, selectionEnd } = this.box;
    const goesUp = event.key === "ArrowUp";
    const beyond = goesUp ? value.slice(0, selectionStart) : value.slice(selectionEnd);
    if (beyond.includes("\n")) return;
    const recalled = this.actions.recallSource?.(goesUp ? -1 : 1, value) ?? null;
    if (recalled === null) return;
    event.preventDefault();
    this.setSource(recalled);
    this.focusEnd();
  }
}
