// The actions on the whole notebook: buttons of the top bar, which a phone puts in a menu.

import { createButton, createElement } from "../shared/dom_helpers.ts";

/** The actions, then the button that opens them on a phone. */
export function createFileMenu(...actions: HTMLElement[]): HTMLElement[] {
  const menu = createElement("div", { class: "file-actions" }, ...actions);
  const setOpen = (isOpen: boolean) => {
    menu.classList.toggle("open", isOpen);
    menuButton.setAttribute("aria-expanded", String(isOpen));
  };
  const menuButton = createButton("⋯", "button file-menu-button", () => setOpen(!menu.classList.contains("open")), "Notebook menu");
  menuButton.setAttribute("aria-expanded", "false");
  // An action closes the menu too.
  document.addEventListener("click", (event) => {
    if (!menuButton.contains(event.target as Node)) setOpen(false);
  });
  return [menu, menuButton];
}
