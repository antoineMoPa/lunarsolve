// The names of the language that start like the word a person types.

import type { SymbolDoc } from "../engine/engine_client.ts";

const MAX_COMPLETIONS = 12;

/** The part before `position` of the name there. Empty after a sign or a number. */
export function findWordBefore(text: string, position: number): string {
  // 2x is 2*x: the name starts after the digits.
  return /[\p{L}\p{N}_]*$/u.exec(text.slice(0, position))![0].replace(/^\p{N}+/u, "");
}

/** The shortest names first. A complete name stays, because its key also opens the parenthesis. */
export function findCompletions(docs: SymbolDoc[], word: string): SymbolDoc[] {
  if (word === "") return [];
  const start = word.toLowerCase();
  return docs
    .filter((doc) => doc.group !== "Internal" && /^[\p{L}_]/u.test(doc.name) && doc.name.toLowerCase().startsWith(start))
    .sort((left, right) => left.name.length - right.name.length || left.name.localeCompare(right.name))
    .slice(0, MAX_COMPLETIONS);
}

/** What the key of a name types: a function also opens its parenthesis. */
export function completeWord(doc: SymbolDoc): string {
  return doc.signature.startsWith(`${doc.name}(`) ? `${doc.name}(` : doc.name;
}
