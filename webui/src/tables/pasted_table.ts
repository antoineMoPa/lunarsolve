// Turns cells copied from a spreadsheet into a list that the sheet can read:
// year⇥sales ⏎ 2024⇥1,200 becomes [["year", "sales"], [2024, 1200]]. Blank cells become nothing.
// crates/kernels/src/tables.rs reads files with the same rules for numbers.

const PLAIN_NUMBER = /^(?:\d+|\d{1,3}(?:,\d{3})+)?(?:\.\d+)?(?:[eE][+-]?\d{1,3})?$/;

/** The list to write in the cell, or null when the text is not a table. html is what the clipboard holds besides. */
export function convertPastedTable(text: string, html: string): string | null {
  const lines = splitTableRows(text);
  const width = lines[0]?.length ?? 0;
  if (lines.length === 0 || lines.some((cells) => cells.length !== width)) return null;
  const comesFromTable = /<table[\s>]/i.test(html);
  if (width === 1) return comesFromTable ? convertColumn(lines.map(([cell]) => cell!)) : null;
  // Indented code has tabs too, but only at the start of its lines.
  if (!comesFromTable && lines.every(([first]) => first!.trim() === "")) return null;
  const rows = lines.filter((cells) => cells.some((cell) => cell.trim() !== "")).map((cells) => `[${cells.map(convertCell).join(", ")}]`);
  if (rows.length === 0) return null;
  return rows.length === 1 ? rows[0]! : `[${rows.join(",\n ")}]`;
}

/** One column of numbers is a flat list, without its title. Lines of text stay text. */
function convertColumn(cells: string[]): string | null {
  const isNumberOrBlank = (cell: string) => cell.trim() === "" || readNumber(cell) !== null;
  const values = isNumberOrBlank(cells[0]!) ? cells : cells.slice(1);
  if (values.length < 2 || !values.every(isNumberOrBlank) || values.every((cell) => cell.trim() === "")) return null;
  return `[${values.map(convertCell).join(", ")}]`;
}

/** Spreadsheets put a cell in quotes when it holds a tab, a new line or a quote. */
function splitTableRows(text: string): string[][] {
  const rows: string[][] = [[]];
  const source = text.replaceAll("\r\n", "\n").replace(/\n$/, "");
  const cellPattern = /(?:"((?:[^"]|"")*)"(?=[\t\n]|$)|([^\t\n]*))(\t|\n|$)/gy;
  while (cellPattern.lastIndex <= source.length) {
    const found = cellPattern.exec(source);
    if (!found) break;
    rows.at(-1)!.push(found[1]?.replaceAll('""', '"') ?? found[2] ?? "");
    if (found[3] === "") break;
    if (found[3] === "\n") rows.push([]);
  }
  return rows;
}

function convertCell(cell: string): string {
  const text = cell.trim();
  if (text === "") return "nothing";
  // A text of the language has no way to write a quote or a new line.
  return readNumber(text) ?? `"${text.replaceAll('"', "'").replaceAll(/\s+/g, " ")}"`;
}

/** 1,200.50, $30, 12% and (300) as the language writes them: 1200.50, 30, 12/100 and -300. Null for a text. */
function readNumber(cell: string): string | null {
  const text = cell.trim();
  const inside = /^\(([^()-]+)\)$/.exec(text)?.[1];
  if (inside !== undefined) {
    const number = readNumber(inside);
    return number === null ? null : `-${number}`;
  }
  const [, sign, digits, percent] = /^([-+\u2212]?)[$€£]?\s*([\d.,eE+-]+?)\s*(%?)$/.exec(text) ?? [];
  if (digits === undefined || !PLAIN_NUMBER.test(digits) || !/^[\d.]*\d/.test(digits)) return null;
  const plain = digits.replaceAll(",", "").replace(/^\./, "0.");
  return `${sign === "" || sign === "+" ? "" : "-"}${plain}${percent ? "/100" : ""}`;
}
