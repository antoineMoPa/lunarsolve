// A text cell is a cell of comments only: programs, files and links hold it like any other cell,
// and the engine skips it. The person reads and writes it without the # signs.

export function isTextSource(source: string): boolean {
  return source.trim() !== "" && source.split("\n").every((line) => /^\s*(#|$)/.test(line));
}

export function readTextSource(source: string): string {
  return source.split("\n").map((line) => line.replace(/^\s*# ?/, "")).join("\n");
}

/** Empty lines get a # too: without it they would end the cell in a file. */
export function writeTextSource(text: string): string {
  if (text.trim() === "") return "";
  return text.trimEnd().split("\n").map((line) => `# ${line}`.trimEnd()).join("\n");
}
