// Dragging a point rewrites the numbers of `a = [0, 0]`, or `a = [0, 0, 0]` in space, in the source of a cell.

interface TextSpan { start: number; end: number }

export interface PointLiteral {
  /** Which of the sources holds it. */
  sourceIndex: number;
  /** 2 numbers, or 3 for a point of space. */
  value: number[];
  x: TextSpan;
  y: TextSpan;
  z: TextSpan | null;
}

/** New coordinates, as source text. Null leaves a coordinate as it is written. */
export interface PointMove { x: string | null; y: string | null; z?: string | null }

const DECIMAL = String.raw`\d+(?:\.\d+)?(?:[eE][+-]?\d+)?`;
export const NUMBER = String.raw`-?\s*${DECIMAL}(?:\s*\/\s*${DECIMAL})?`;
const POINT = new RegExp(String.raw`^(\s*\[\s*)(${NUMBER})(\s*,\s*)(${NUMBER})(?:(\s*,\s*)(${NUMBER}))?\s*\]\s*$`);
const NAME = String.raw`[\p{L}_][\p{L}\p{N}_]*`;
const ASSIGNMENT = new RegExp(String.raw`^\s*(${NAME})\s*=(?!=)`, "u");

/** Looks at the last statement that sets the name. Null if it gives anything but two or three plain numbers. */
export function findPointLiteral(sources: string[], name: string): PointLiteral | null {
  for (let sourceIndex = sources.length - 1; sourceIndex >= 0; sourceIndex -= 1) {
    for (const { start, code } of listStatements(sources[sourceIndex] ?? "").reverse()) {
      const assignment = ASSIGNMENT.exec(code);
      if (assignment?.[1] === name) return readPointLiteral(code.slice(assignment[0].length), start + assignment[0].length, sourceIndex);
      if (doesRedefineName(code, name)) return null;
    }
  }
  return null;
}

function readPointLiteral(code: string, start: number, sourceIndex: number): PointLiteral | null {
  const match = POINT.exec(code);
  if (!match) return null;
  const [, opening = "", x = "", comma = "", y = "", secondComma, z] = match;
  const startX = start + opening.length;
  const startY = startX + x.length + comma.length;
  const startZ = startY + y.length + (secondComma ?? "").length;
  const value = z === undefined ? [readNumber(x), readNumber(y)] : [readNumber(x), readNumber(y), readNumber(z)];
  if (!value.every(Number.isFinite)) return null;
  return {
    sourceIndex, value, x: { start: startX, end: startX + x.length }, y: { start: startY, end: startY + y.length },
    z: z === undefined ? null : { start: startZ, end: startZ + z.length },
  };
}

export function readNumber(text: string): number {
  const [numerator = "", denominator = "1"] = text.replaceAll(/\s/g, "").split("/");
  return Number(numerator) / Number(denominator);
}

/** unknown a, for a in ..., and a(x) = ... */
function doesRedefineName(code: string, name: string): boolean {
  const names: string[] = code.match(new RegExp(NAME, "gu")) ?? [];
  if (names[0] === "unknown") return names.includes(name);
  if (names[0] === "for" || names[0] === "function") return names[1] === name;
  return names[0] === name && /^[^=]*\)\s*=(?!=)/.test(code);
}

/** Splits where the tokenizer (lib/tokenizer.lisp) does: at newlines and ; outside brackets. Comments and texts become spaces. */
export function listStatements(source: string): { start: number; code: string }[] {
  const code = source.replaceAll(/"[^"\n]*"|#[^\n]*/g, (hidden) => " ".repeat(hidden.length));
  const statements: { start: number; code: string }[] = [];
  let start = 0;
  let openBrackets = 0;
  for (let position = 0; position <= code.length; position += 1) {
    const character = code[position];
    if (character === "(" || character === "[") openBrackets += 1;
    else if (character === ")" || character === "]") openBrackets -= 1;
    const isEnd = position === code.length || (openBrackets <= 0 && (character === "\n" || character === ";"));
    if (!isEnd) continue;
    statements.push({ start, code: code.slice(start, position) });
    start = position + 1;
  }
  return statements;
}

export function rewritePointLiteral(source: string, literal: PointLiteral, move: PointMove): string {
  const replaceSpan = (text: string, span: TextSpan, value: string | null) =>
    value === null ? text : text.slice(0, span.start) + value + text.slice(span.end);
  // The last coordinate first: the places of the ones before it stay right.
  const withZ = literal.z ? replaceSpan(source, literal.z, move.z ?? null) : source;
  return replaceSpan(replaceSpan(withZ, literal.y, move.y), literal.x, move.x);
}

/** The largest step of 1, 2 or 5 times a power of ten that is at most 5 pixels. */
export function chooseDragStep(unitsPerPixel: number): number {
  const largest = 5 * unitsPerPixel * (1 + 1e-9);
  const exponent = Math.floor(Math.log10(largest));
  const factor = [5, 2, 1].find((candidate) => Number(`${candidate}e${exponent}`) <= largest) ?? 1;
  return Number(`${factor}e${exponent}`);
}

/** The multiple of the step nearest to the value, as a short exact decimal. */
export function writeSnappedNumber(value: number, step: number): string {
  const snapped = Math.round(value / step) * step;
  const decimals = Math.min(100, Math.max(0, Math.ceil(-Math.log10(step) - 1e-9)));
  const text = snapped.toFixed(decimals);
  const short = text.includes(".") ? text.replace(/\.?0+$/, "") : text;
  return short === "-0" ? "0" : short;
}
