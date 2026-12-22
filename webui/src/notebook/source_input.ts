// The text box of a cell. Enter runs it, Shift+Enter adds a line.

import { findNameAtPosition } from "../docs/word_at_position.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { convertPastedTable } from "../tables/pasted_table.ts";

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
      class: "source-input", rows: "1", spellcheck: "false", autocapitalize: "off", autocomplete: "off", autocorrect: "off",
      enterkeyhint: "send", "aria-label": label,
    });
    // Only a phone shows it.
    const enterButton = createButton("↵", "enter-button", () => this.actions.runSource(this.box.value), "Enter: run this code");
    this.element = createElement("div", { class: "source-box" }, this.box, enterButton);
    // A press on a button leaves the focus in the box, so the keyboard of a phone stays open.
    this.element.addEventListener("mousedown", (event) => {
      if ((event.target as HTMLElement).closest("button")) event.preventDefault();
    });
    this.box.addEventListener("input", () => this.fitHeight());
    this.box.addEventListener("keydown", (event) => this.handleKey(event));
    this.box.addEventListener("paste", (event) => this.pasteTable(event));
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

  /** Text has the font of the page, and the browser checks its spelling. */
  setWritingText(isText: boolean): void {
    this.element.classList.toggle("writing-text", isText);
    this.box.spellcheck = isText;
    this.box.autocapitalize = isText ? "sentences" : "off";
    this.box.setAttribute("autocorrect", isText ? "on" : "off");
    // The height changes, and so do the keys of a phone.
    this.box.dispatchEvent(new Event("input", { bubbles: true }));
  }

  get isWritingText(): boolean {
    return this.element.classList.contains("writing-text");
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
    if (selectionStart !== selectionEnd || !this.actions.openSymbolDoc || this.isWritingText) return;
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

  /** Cells of a spreadsheet arrive as a list. Other texts paste as they are. */
  private pasteTable(event: ClipboardEvent): void {
    const clipboard = event.clipboardData;
    if (!clipboard || this.isWritingText) return;
    const list = convertPastedTable(clipboard.getData("text/plain"), clipboard.getData("text/html"));
    if (list === null) return;
    event.preventDefault();
    // In an empty cell the table gets a name, ready for column(table, 1).
    const text = this.box.value.trim() === "" ? `table = ${list}` : list;
    // Unlike setRangeText, insertText keeps Ctrl+Z. It fires "input", which fits the height.
    if (!document.execCommand("insertText", false, text)) this.insertText(text);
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
