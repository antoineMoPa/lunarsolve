// Gives each sheet of webui/sheets/ a short address on the static site: hn.math opens at <site>/hn.
// In these files, a blank line starts a new cell.

import { mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, join } from "node:path";

import { encodeSheetHash } from "../src/notebook/sheet_link.ts";

export function readSheetCells(file: string): string[] {
  return readFileSync(file, "utf8").split(/\n\s*\n/).map((cell) => cell.trim()).filter((cell) => cell !== "");
}

/** A page that opens the notebook, one folder up, with the cells in the link. */
function buildSheetPage(cells: string[]): string {
  // The hash only has letters, digits, "-", "_", "#" and "=", so it needs no escape.
  const address = `../${encodeSheetHash(cells)}`;
  return `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>lunarsolve</title>
<script>location.replace("${address}")</script>
<a href="${address}">Open the notebook</a>
</html>
`;
}

export function writeSheetPages(sheetFolder: string, output: string): void {
  for (const file of readdirSync(sheetFolder).filter((name) => name.endsWith(".math"))) {
    const folder = join(output, basename(file, ".math"));
    mkdirSync(folder, { recursive: true });
    writeFileSync(join(folder, "index.html"), buildSheetPage(readSheetCells(join(sheetFolder, file))));
  }
}
