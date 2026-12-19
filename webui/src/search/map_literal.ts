// Drawing on the map of explore(...) rewrites its rows, which are texts in the source of a cell.
// On a grid_map, dragging a point rewrites its two numbers, wherever the source holds them.

import type { PlanePoint } from "../engine/engine_client.ts";
import { NUMBER, readNumber } from "../geometry/point_literal.ts";

export interface MapLiteral { sourceIndex: number; spans: { start: number; end: number }[] }

/** The last place, up to the given sources, that holds these rows one after the other. */
export function findMapLiteral(sources: string[], rows: string[]): MapLiteral | null {
  for (let sourceIndex = sources.length - 1; sourceIndex >= 0; sourceIndex -= 1) {
    const texts = [...(sources[sourceIndex] ?? "").matchAll(/"([^"\n]*)"/g)];
    for (let first = texts.length - rows.length; first >= 0; first -= 1) {
      if (!rows.every((row, index) => texts[first + index]?.[1] === row)) continue;
      const spans = texts.slice(first, first + rows.length).map((text) => ({ start: text.index + 1, end: text.index + 1 + (text[1] ?? "").length }));
      return { sourceIndex, spans };
    }
  }
  return null;
}

export function rewriteMapLiteral(source: string, literal: MapLiteral, rows: string[]): string {
  // From the end, so that the earlier places stay right.
  return literal.spans.reduceRight((text, { start, end }, index) => text.slice(0, start) + (rows[index] ?? "") + text.slice(end), source);
}

/** Puts a character in a cell. S and G move: they leave a free cell behind, and nothing covers them. */
export function paintMapCell(rows: string[], row: number, column: number, brush: string): string[] {
  const current = rows[row]?.[column];
  if (current === undefined || current === "S" || current === "G") return rows;
  const isMarker = brush === "S" || brush === "G";
  return rows.map((text, index) => {
    const cleared = isMarker ? text.replace(brush, ".") : text;
    return index === row ? cleared.slice(0, column) + brush + cleared.slice(column + 1) : cleared;
  });
}

const POINTS = new RegExp(String.raw`\[\s*(${NUMBER})\s*,\s*(${NUMBER})\s*\]`, "g");

/** Moves every [x, y] that is at this place: shapes that share a corner stay joined. Null when there is none. */
export function rewritePoints(source: string, from: PlanePoint, to: PlanePoint): string | null {
  // Comments and texts become spaces of the same length.
  const code = source.replaceAll(/"[^"\n]*"|#[^\n]*/g, (hidden) => " ".repeat(hidden.length));
  const found = [...code.matchAll(POINTS)].filter(([, x = "", y = ""]) => isSameNumber(readNumber(x), from[0]) && isSameNumber(readNumber(y), from[1]));
  if (found.length === 0) return null;
  return found.reduceRight((text, match) => text.slice(0, match.index) + `[${to[0]}, ${to[1]}]` + text.slice(match.index + match[0].length), source);
}

function isSameNumber(left: number, right: number): boolean {
  return Math.abs(left - right) <= 1e-9 * Math.max(1, Math.abs(left));
}
