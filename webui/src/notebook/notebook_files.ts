// Notebooks are programs: a file holds the cells, with an empty line between them.

import { createElement } from "../shared/dom_helpers.ts";

const STORAGE_KEY = "lunarsolve.notebook";

export function readStoredCells(): string[] {
  try {
    const cells: unknown = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? "[]");
    return Array.isArray(cells) ? cells.filter((cell): cell is string => typeof cell === "string") : [];
  } catch {
    return [];
  }
}

export function storeCells(cells: string[]): void {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(cells));
  } catch {
    // Without storage, the notebook lasts as long as the page.
  }
}

export function downloadCells(cells: string[]): void {
  const url = URL.createObjectURL(new Blob([`${cells.join("\n\n")}\n`], { type: "text/plain" }));
  createElement("a", { href: url, download: "notebook.math" }).click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

/** Returns null if the person chooses no file. */
export function chooseProgramFile(): Promise<string | null> {
  const input = createElement("input", { type: "file", accept: ".math,text/plain" });
  return new Promise((resolve) => {
    input.addEventListener("change", () => resolve(input.files?.[0]?.text() ?? null));
    input.addEventListener("cancel", () => resolve(null));
    input.click();
  });
}
