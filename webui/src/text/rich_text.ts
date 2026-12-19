// Reads the text of a text cell: a small part of Markdown, with LaTeX between $ signs.

export type Inline =
  | { kind: "text"; text: string }
  | { kind: "code"; text: string }
  | { kind: "formula"; text: string }
  | { kind: "bold" | "italic"; parts: Inline[] }
  | { kind: "link"; url: string; parts: Inline[] };

export type Block =
  | { kind: "heading"; level: number; parts: Inline[] }
  | { kind: "paragraph"; parts: Inline[] }
  | { kind: "list"; start: number | null; items: Inline[][] }
  | { kind: "formula"; latex: string };

const HEADING = /^(#{1,3})\s+(.+)$/;
const LIST_ITEM = /^\s*(?:[-*]|(\d+)[.)])\s+(.+)$/;

const INLINE = new RegExp([
  /\\([\\$*`#[\]])/,
  // Like Pandoc, so that "$5 and $6" stays text: no space inside the $ signs, and no digit after them.
  /\$(?![\s$])((?:\\.|[^$\\])+?)(?<!\s)\$(?!\d)/,
  /`([^`]+)`/,
  /\*\*(?!\s)(.+?)(?<!\s)\*\*/,
  /\*(?![\s*])([^*]+?)(?<!\s)\*/,
  /\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/,
].map((part) => part.source).join("|"), "gs");

export function parseRichText(text: string): Block[] {
  const lines = text.split("\n");
  const blocks: Block[] = [];
  let paragraph: string[] = [];
  const endParagraph = () => {
    if (paragraph.length > 0) blocks.push({ kind: "paragraph", parts: parseInline(paragraph.join("\n")) });
    paragraph = [];
  };
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index]!;
    const formula = readDisplayFormula(lines, index);
    const heading = HEADING.exec(line);
    const item = LIST_ITEM.exec(line);
    if (formula) {
      endParagraph();
      blocks.push({ kind: "formula", latex: formula.latex });
      index = formula.lastLine;
    } else if (heading) {
      endParagraph();
      blocks.push({ kind: "heading", level: heading[1]!.length, parts: parseInline(heading[2]!) });
    } else if (item) {
      endParagraph();
      const start = item[1] === undefined ? null : Number(item[1]);
      const list = blocks.at(-1);
      const continues = list?.kind === "list" && (list.start === null) === (start === null) && lines[index - 1]?.trim() !== "";
      if (continues) list.items.push(parseInline(item[2]!));
      else blocks.push({ kind: "list", start, items: [parseInline(item[2]!)] });
    } else if (line.trim() === "") {
      endParagraph();
    } else {
      paragraph.push(line);
    }
  }
  endParagraph();
  return blocks;
}

/** $$ ... $$, on one line or several. Null while the end is missing. */
function readDisplayFormula(lines: string[], first: number): { latex: string; lastLine: number } | null {
  if (!lines[first]!.trimStart().startsWith("$$")) return null;
  let latex = "";
  for (let index = first; index < lines.length; index += 1) {
    const line = lines[index]!.trim();
    const rest = index === first ? line.slice(2) : line;
    if (rest.endsWith("$$")) {
      latex += rest.slice(0, -2);
      return latex.trim() === "" ? null : { latex: latex.trim(), lastLine: index };
    }
    latex += `${rest}\n`;
  }
  return null;
}

export function parseInline(text: string): Inline[] {
  const parts: Inline[] = [];
  const addText = (added: string) => {
    const last = parts.at(-1);
    if (last?.kind === "text") last.text += added;
    else if (added !== "") parts.push({ kind: "text", text: added });
  };
  let position = 0;
  for (const match of text.matchAll(INLINE)) {
    const [whole, escaped, formula, code, bold, italic, label, url] = match;
    addText(text.slice(position, match.index));
    position = match.index + whole.length;
    if (escaped !== undefined) addText(escaped);
    else if (formula !== undefined) parts.push({ kind: "formula", text: formula });
    else if (code !== undefined) parts.push({ kind: "code", text: code });
    else if (bold !== undefined) parts.push({ kind: "bold", parts: parseInline(bold) });
    else if (italic !== undefined) parts.push({ kind: "italic", parts: parseInline(italic) });
    else parts.push({ kind: "link", url: url!, parts: parseInline(label!) });
  }
  addText(text.slice(position));
  return parts;
}
