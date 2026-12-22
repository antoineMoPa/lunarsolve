// Reads what the docs site shows from the places that already hold it, and copies nothing:
//   the samples of the Samples pane (src/samples), the function docs of the library (the engine's list_docs),
//   and the Language section of the README.
// The wasm engine runs in node here: it lists the docs, and runs every example for the text results of the .md pages.

import { readFileSync } from "node:fs";

import type { CellResult, Output, SymbolDoc } from "../../src/engine/engine_client.ts";
import { SAMPLES, type Sample } from "../../src/samples/sample_list.ts";

/** Groups of the library that the Docs pane hides. */
const HIDDEN_GROUP = "Internal";
const README_GUIDE_START = "\n## Language\n";

export interface ExamplePage {
  sample: Sample;
  group: GroupOf<ExamplePage>;
  slug: string;
  /** From the root of the docs, without a slash at either end. */
  path: string;
  /** The documented functions that the source calls, in the order of the docs. */
  functions: FunctionPage[];
  /** The source as the notebook opens it: an empty line starts a new cell. */
  cells: string[];
  /** Null when docs:results has not run this source yet: the page still runs it in the browser. */
  run: ExampleRun | null;
}

export interface FunctionPage {
  doc: SymbolDoc;
  group: GroupOf<FunctionPage>;
  slug: string;
  path: string;
  /** The examples whose source calls this function. */
  examples: ExamplePage[];
  /** The example of the docs, one result per cell. */
  cells: string[];
  run: ExampleRun | null;
}

export interface GroupOf<Page> { name: string; slug: string; pages: Page[] }

/**
 * The kinds of result the build keeps. A const object, not an enum: node runs these scripts by stripping the types,
 * and an enum is not a type only.
 */
export const RunOutputKind = { Formula: "formula", Text: "text", Picture: "picture" } as const;
export type RunOutputKind = (typeof RunOutputKind)[keyof typeof RunOutputKind];

/** The engine outputs that the page draws: every kind but formulas and texts. */
export type PictureKind = Exclude<Output["kind"], "formula" | "text">;

/** What the engine gave in node, in order. A picture keeps only its kind: the page draws it with the engine. */
export type RunOutput =
  | { kind: typeof RunOutputKind.Formula; text: string; latex: string }
  | { kind: typeof RunOutputKind.Text; text: string }
  | { kind: typeof RunOutputKind.Picture; of: PictureKind };
/** The outputs of each cell. After an error, the cells that follow did not run. */
export interface ExampleRun { cells: RunOutput[][]; error: string | null }

export interface GuideSection { title: string; slug: string; source: string; cells: string[] }

export interface DocsSite {
  exampleGroups: GroupOf<ExamplePage>[];
  examples: ExamplePage[];
  functionGroups: GroupOf<FunctionPage>[];
  functions: FunctionPage[];
  guide: { intro: string; sections: GuideSection[]; notes: string };
}

/** What wasm-bindgen generates for /wasm. */
export interface WasmEngine {
  run_cell(source: string, waitsForEnd: boolean): string;
  split_into_cells(source: string): string;
  list_docs(): string;
}
interface WasmModule {
  default(options: { module_or_path: Uint8Array }): Promise<unknown>;
  Engine: new () => WasmEngine;
}

/** The results that `npm run docs:results` saved, by source. Running every example takes minutes, so the build does not. */
export type SavedRuns = Record<string, ExampleRun>;

export async function loadDocsSite(engineFolder: string, readmeFile: string, savedRuns: SavedRuns): Promise<DocsSite> {
  const engine = await startNodeEngine(engineFolder);
  const findRun = (source: string): ExampleRun | null => savedRuns[source] ?? null;

  const splitter = engine();
  const docs = listFunctionDocs(engine);
  const functionGroups = groupPages(docs, (doc) => doc.group, (doc, group): FunctionPage => {
    const slug = slugifyName(doc.name);
    return { doc, group, slug, path: `functions/${slug}`, examples: [], cells: splitIntoStatements(splitter, toCellSource(doc.example)), run: doc.example ? findRun(toCellSource(doc.example)) : null };
  });
  const functions = functionGroups.flatMap((group) => group.pages);

  const exampleGroups = groupPages(SAMPLES, (sample) => sample.group, (sample, group): ExamplePage => {
    const slug = slugifyTitle(sample.title);
    return { sample, group, slug, path: `examples/${group.slug}/${slug}`, functions: [], cells: splitIntoCells(splitter, sample.source), run: findRun(sample.source) };
  });
  const examples = exampleGroups.flatMap((group) => group.pages);
  for (const example of examples) {
    example.functions = functions.filter((page) => callsFunction(example.sample.source, page.doc.name));
    for (const page of example.functions) page.examples.push(example);
  }
  requireUniquePaths([...examples, ...functions]);
  return { exampleGroups, examples, functionGroups, functions, guide: readGuide(readmeFile, splitter) };
}

function splitIntoCells(engine: WasmEngine, source: string): string[] {
  return (JSON.parse(engine.split_into_cells(source)) as { cells: string[] }).cells;
}

/**
 * One cell per result. A line that shows nothing (a comment, unknown, an assignment, a function) goes with the next one.
 * An indented comment goes on with the comment of the line above.
 */
export function splitIntoStatements(engine: WasmEngine, source: string): string[] {
  const lines = source.replace(/\n(?=[ \t]+#)/g, "\r").split("\n");
  // With an empty line after each line, the engine only keeps the lines of a block together.
  const statements = splitIntoCells(engine, lines.join("\n\n")).map((statement) => statement.replace(/\n\s*\n/g, "\n").replaceAll("\r", "\n"));
  const cells: string[] = [];
  let quiet: string[] = [];
  for (const statement of statements) {
    quiet.push(statement);
    if (showsNothing(statement)) continue;
    cells.push(quiet.join("\n"));
    quiet = [];
  }
  if (quiet.length > 0) cells.push(quiet.join("\n"));
  return cells;
}

function showsNothing(statement: string): boolean {
  const code = statement.split("\n").map((line) => line.replace(/#.*$/, "")).join("\n").trim();
  // `a = [0, 0]; b = [4, 0]` is two statements: the last one decides.
  const last = code.split(";").at(-1)!.trim();
  return last === "" || /^(unknown|function|clear)\b/.test(code) || /^[\p{L}_][\p{L}\p{N}_]*\s*(\([^()=]*\))?\s*=(?!=)/u.test(last);
}

/** Two titles with the same slug would write one page over the other. */
function requireUniquePaths(pages: { path: string }[]): void {
  const seen = new Set<string>();
  for (const { path } of pages) {
    if (seen.has(path)) throw new Error(`two docs pages have the path ${path}: rename one of them`);
    seen.add(path);
  }
}

/** Keeps the order of first appearance, of the groups and of the pages in each. */
function groupPages<Item, Page>(items: Item[], readGroup: (item: Item) => string, createPage: (item: Item, group: GroupOf<Page>) => Page): GroupOf<Page>[] {
  const groups = new Map<string, GroupOf<Page>>();
  for (const item of items) {
    const name = readGroup(item);
    let group = groups.get(name);
    if (!group) {
      group = { name, slug: slugifyTitle(name), pages: [] };
      groups.set(name, group);
    }
    group.pages.push(createPage(item, group));
  }
  return [...groups.values()];
}

/** "Toss 20 coins, 2000 times" gives "toss-20-coins-2000-times". */
export function slugifyTitle(title: string): string {
  return title.normalize("NFKD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "page";
}

/** A name such as `is_prime` stays. A sign such as `π` becomes `u3c0`, its code point. */
export function slugifyName(name: string): string {
  if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) return name.toLowerCase();
  return [...name].map((character) => /[A-Za-z0-9_]/.test(character) ? character.toLowerCase() : `u${character.codePointAt(0)!.toString(16)}`).join("");
}

/** A call `name(`, or for a word of the language such as `unknown`, the word alone. Comments do not count. */
export function callsFunction(source: string, name: string): boolean {
  const code = source.split("\n").map((line) => line.replace(/#.*$/, "")).join("\n");
  const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(^|[^A-Za-z0-9_.])${escaped}\\s*\\(`).test(code);
}

export async function startNodeEngine(engineFolder: string): Promise<() => WasmEngine> {
  const glue = (await import(`${engineFolder}/lunarsolve_wasm.js`)) as WasmModule;
  await glue.default({ module_or_path: readFileSync(`${engineFolder}/lunarsolve_wasm_bg.wasm`) });
  return () => new glue.Engine();
}

function listFunctionDocs(startEngine: () => WasmEngine): SymbolDoc[] {
  return (JSON.parse(startEngine().list_docs()) as { docs: SymbolDoc[] }).docs.filter((doc) => doc.group !== HIDDEN_GROUP);
}

export interface ExampleSource { source: string; cells: string[] }

/** Every source that the docs pages show with its results: the samples, and the examples of the functions. */
export async function listExampleSources(engineFolder: string): Promise<{ examples: ExampleSource[]; startEngine: () => WasmEngine }> {
  const startEngine = await startNodeEngine(engineFolder);
  const splitter = startEngine();
  const examples = new Map<string, string[]>();
  for (const doc of listFunctionDocs(startEngine).filter((doc) => doc.example)) {
    const source = toCellSource(doc.example);
    examples.set(source, splitIntoStatements(splitter, source));
  }
  for (const { source } of SAMPLES) examples.set(source, splitIntoCells(splitter, source));
  return { examples: [...examples].map(([source, cells]) => ({ source, cells })), startEngine };
}

/** A Docs example such as `unknown x; expand((x + 1)^3)` puts its lines on one line. */
export function toCellSource(example: string): string {
  return example.split(/;\s*/).join("\n");
}

export function runExample(engine: WasmEngine, cells: string[]): ExampleRun {
  const run: ExampleRun = { cells: [], error: null };
  try {
    for (const cell of cells) {
      const outputs: RunOutput[] = [];
      run.cells.push(outputs);
      const result = JSON.parse(engine.run_cell(cell, false)) as CellResult;
      for (const output of result.outputs) {
        if (output.kind === "formula") outputs.push({ kind: RunOutputKind.Formula, text: output.text, latex: output.latex });
        else if (output.kind === "text") outputs.push({ kind: RunOutputKind.Text, text: output.text });
        else outputs.push({ kind: RunOutputKind.Picture, of: output.kind });
      }
      if (result.error) {
        run.error = result.error.message;
        break;
      }
    }
  } catch (error) {
    run.error = error instanceof Error ? error.message : String(error);
  }
  return run;
}

/**
 * The Language section of the README: one code block whose parts start with a `# Title` comment,
 * then a few paragraphs of notes after it.
 */
function readGuide(readmeFile: string, engine: WasmEngine): DocsSite["guide"] {
  const readme = readFileSync(readmeFile, "utf8");
  const section = (readme.split(README_GUIDE_START)[1] ?? "").split("\n## ")[0] ?? "";
  const fence = /```[a-z]*\n([\s\S]*?)\n```/.exec(section);
  const intro = fence ? section.slice(0, fence.index).trim() : "";
  const notes = fence ? section.slice(fence.index + fence[0].length).trim() : section.trim();
  const parts = (fence?.[1] ?? "").split(/\n\s*\n/).map((part) => part.trim()).filter((part) => part !== "");
  const sections = parts.map((part): GuideSection => {
    const [first = "", ...rest] = part.split("\n");
    const title = first.startsWith("# ") ? first.slice(2).trim() : "";
    const source = title ? rest.join("\n") : part;
    return { title: title || "More", slug: slugifyTitle(title || "more"), source, cells: splitIntoStatements(engine, source) };
  });
  return { intro, sections, notes };
}
