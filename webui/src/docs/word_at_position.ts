// The name under the caret, so a click on a function in a cell opens its documentation.

const NAME_CHARACTER = /[\p{L}\p{N}_]/u;

/** The name that touches `position`, or null. A number alone is no name. */
export function findNameAtPosition(text: string, position: number): string | null {
  let start = position;
  let end = position;
  while (start > 0 && NAME_CHARACTER.test(text[start - 1] ?? "")) start -= 1;
  while (end < text.length && NAME_CHARACTER.test(text[end] ?? "")) end += 1;
  const word = text.slice(start, end);
  // 2x is 2*x: the name starts after the digits.
  const name = word.replace(/^\p{N}+/u, "");
  return name === "" ? null : name;
}
