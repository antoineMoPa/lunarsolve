// On a phone the page is a chat with the notebook: no frames, the input at the bottom, and the
// Samples and Docs panes as sheets over the whole screen.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { KeyStrip } from "./key_strip.ts";

/** Narrow screens, and phones on their side. */
const PHONE_SCREEN = "(max-width: 700px), (max-height: 500px) and (pointer: coarse)";

export interface PhoneSheet {
  title: string;
  element: HTMLElement;
}

/** Calls `applyLayout` now, and each time the screen starts or stops to be one of a phone. */
export function watchPhoneScreen(applyLayout: (isPhone: boolean) => void): void {
  const query = matchMedia(PHONE_SCREEN);
  query.addEventListener("change", () => applyLayout(query.matches));
  applyLayout(query.matches);
}

export class PhoneLayout {
  readonly element = createElement("div", { class: "phone-chat", hidden: "" });
  private readonly sheetTitle = createElement("h2", { class: "phone-sheet-title" });
  private readonly sheetBody = createElement("div", { class: "phone-sheet-body" });
  private readonly sheet = createElement("section", { class: "phone-sheet", role: "dialog", "aria-modal": "true", hidden: "" },
    createElement("header", { class: "phone-sheet-head" },
      this.sheetTitle, createButton("Close", "button", () => this.closeSheet())),
    this.sheetBody);

  constructor(private readonly notebook: HTMLElement, private readonly keyStrip: KeyStrip) {
    this.element.append(this.sheet);
    this.sheet.addEventListener("keydown", (event) => event.key === "Escape" && this.closeSheet());
    window.visualViewport?.addEventListener("resize", () => this.fitAboveKeyboard());
    window.visualViewport?.addEventListener("scroll", () => this.fitAboveKeyboard());
  }

  get isShown(): boolean {
    return !this.element.hidden;
  }

  showChat(): void {
    this.element.hidden = false;
    document.body.classList.add("phone");
    this.notebook.classList.remove("fr-pane-hidden");
    this.element.prepend(this.notebook);
    this.notebook.querySelector(".new-input")?.prepend(this.keyStrip.element);
    this.fitAboveKeyboard();
    this.notebook.scrollTo({ top: this.notebook.scrollHeight });
  }

  /** The caller then puts the notebook and the panes of the sheets elsewhere. */
  hideChat(): void {
    this.closeSheet();
    this.keyStrip.element.remove();
    this.element.hidden = true;
    document.body.classList.remove("phone");
    document.body.style.height = "";
    document.body.style.transform = "";
  }

  openSheet({ title, element }: PhoneSheet): void {
    this.sheetTitle.textContent = title;
    this.sheet.setAttribute("aria-label", title);
    element.classList.remove("fr-pane-hidden");
    this.sheetBody.replaceChildren(element);
    this.sheet.hidden = false;
    this.sheet.querySelector<HTMLElement>("button")?.focus();
  }

  closeSheet(): void {
    this.sheet.hidden = true;
  }

  /** iOS draws its keyboard over the page instead of making the page smaller. */
  private fitAboveKeyboard(): void {
    const viewport = window.visualViewport;
    // A zoom by the fingers changes the viewport too.
    if (!this.isShown || !viewport || viewport.scale > 1.01) return;
    const isAtEnd = this.notebook.scrollHeight - this.notebook.scrollTop - this.notebook.clientHeight < 40;
    document.body.style.height = `${viewport.height}px`;
    document.body.style.transform = viewport.offsetTop > 0 ? `translateY(${viewport.offsetTop}px)` : "";
    const isTyping = document.activeElement?.closest(".new-input") != null;
    if (isAtEnd || isTyping) this.notebook.scrollTo({ top: this.notebook.scrollHeight });
  }
}
