// A sheet link carries the whole notebook after the #, as base64. Browsers never send that part
// to a server, so only the people who have the link can read the cells.

const HASH_START = "#sheet=";

/** The link opens the same page as this one: a localhost page gives a localhost link. */
export function buildSheetLink(cells: string[]): string {
  return location.origin + location.pathname + encodeSheetHash(cells);
}

export function encodeSheetHash(cells: string[]): string {
  const bytes = new TextEncoder().encode(JSON.stringify({ cells }));
  const base64 = btoa(Array.from(bytes, (byte) => String.fromCharCode(byte)).join(""));
  // The URL-safe alphabet: chat apps cut links at other signs.
  return HASH_START + base64.replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

export function isSheetHash(hash: string): boolean {
  return hash.startsWith(HASH_START);
}

/** Returns null if the link is damaged, for example cut short. */
export function decodeSheetHash(hash: string): string[] | null {
  try {
    const base64 = hash.slice(HASH_START.length).replaceAll("-", "+").replaceAll("_", "/");
    const bytes = Uint8Array.from(atob(base64), (character) => character.charCodeAt(0));
    const sheet: unknown = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
    const cells = (sheet as { cells?: unknown } | null)?.cells;
    return Array.isArray(cells) && cells.every((cell) => typeof cell === "string") ? cells : null;
  } catch {
    return null;
  }
}
