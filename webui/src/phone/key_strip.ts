// The row of keys above the input of a phone: the signs that its keyboard hides, and the functions
// that start like the word before the caret.

import type { SymbolDoc } from "../engine/engine_client.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { completeWord, findCompletions, findWordBefore } from "./completions.ts";

interface StripKey {
  label: string;
  text: string;
  title?: string;
}

const SIGN_KEYS: StripKey[] = [
  ...["(", ")", "+", "-", "*", "/", "^", "=", "==", ",", "[", "]", ".."].map((sign) => ({ label: sign, text: sign })),
  { label: "new line", text: "\n" },
  { label: "unknown", text: "unknown " },
  ...["solve", "derive", "integrate", "plot", "approx", "sqrt"].map((name) => ({ label: name, text: `${name}(` })),
];

/** For a text: Markdown and LaTeX. */
const TEXT_KEYS: StripKey[] = [
  ...["$", "\\", "^", "_", "{", "}", "$$", "**", "#", "-"].map((sign) => ({ label: sign, text: sign })),
  { label: "new line", text: "\n" },
  ...["\\frac{", "\\sqrt{", "\\int", "\\sum", "\\pi"].map((command) => ({ label: command, text: command })),
];

export class KeyStrip {
  readonly element = createElement("div", { class: "key-strip", role: "toolbar", "aria-label": "Signs and functions" });
  private docs: SymbolDoc[] = [];
  private shownWord: string | null = null;
  private showsTextKeys = false;

  /** Writes in the cell that the person edits, or else in `newInput`. */
  constructor(private readonly newInput: HTMLTextAreaElement) {
    // The box keeps the focus, so the keyboard stays open.
    this.element.addEventListener("mousedown", (event) => event.preventDefault());
    document.addEventListener("selectionchange", () => this.renderKeys());
    document.addEventListener("input", () => this.renderKeys());
    this.renderKeys();
  }

  setDocs(docs: SymbolDoc[]): void {
    this.docs = docs;
    this.shownWord = null;
    this.renderKeys();
  }

  private findEditedBox(): HTMLTextAreaElement {
    const focused = document.activeElement;
    return focused instanceof HTMLTextAreaElement && focused.classList.contains("source-input") ? focused : this.newInput;
  }

  private renderKeys(): void {
    const box = this.findEditedBox();
    const isText = box.closest(".writing-text") !== null;
    // A word of a text is no function.
    const word = isText ? "" : findWordBefore(box.value, box.selectionStart);
    if (word === this.shownWord && isText === this.showsTextKeys) return;
    this.showsTextKeys = isText;
    this.shownWord = word;
    const completions = findCompletions(this.docs, word).map((doc) => {
      const key = createButton(doc.name, "strip-key completion", () => this.typeCompletion(doc));
      key.title = doc.summary;
      return key;
    });
    this.element.replaceChildren(...completions, ...(isText ? TEXT_KEYS : SIGN_KEYS).map((key) =>
      createButton(key.label, "strip-key", () => this.typeText(key.text, 0), key.title)));
    this.element.scrollTo({ left: 0 });
  }

  private typeCompletion(doc: SymbolDoc): void {
    const box = this.findEditedBox();
    this.typeText(completeWord(doc), findWordBefore(box.value, box.selectionStart).length);
  }

  /** Replaces the selection and the `replacedLength` characters before it. */
  private typeText(text: string, replacedLength: number): void {
    const box = this.findEditedBox();
    box.focus();
    box.setRangeText(text, box.selectionStart - replacedLength, box.selectionEnd, "end");
    box.dispatchEvent(new Event("input", { bubbles: true }));
  }
}
