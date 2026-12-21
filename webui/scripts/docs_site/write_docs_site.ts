// Writes the docs site into the static build, next to the notebook:
//   <root>/docs/…           HTML pages, and a Markdown copy of each example, function and the guide
//   <root>/llms.txt, llms-full.txt, AGENTS.md, sitemap.xml, robots.txt
// The engine files must already be in the folder: the build runs the engine in node to read the docs.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";

import {
  DOCS_FOLDER, renderDocsHome, renderExampleIndex, renderExamplePage, renderFunctionIndex, renderFunctionPage, renderGuidePage,
  type SiteInfo,
} from "./html_pages.ts";
import { loadDocsSite, type SavedRuns } from "./site_sources.ts";
import {
  writeAgentsFile, writeExampleMarkdown, writeFunctionMarkdown, writeGuideMarkdown, writeLlmsFull, writeLlmsIndex, writeRobots, writeSitemap,
} from "./text_files.ts";

/** GitHub Pages serves the repository here. DOCS_SITE_URL changes it for another host. */
const DEFAULT_SITE_URL = "https://antoinemopa.github.io/lunarsolve/";

/** Written by `npm run docs:results` (save_example_results.ts), and kept in git. */
export const SAVED_RUNS_FILE = new URL("example_results.json", import.meta.url);

export async function writeDocsSite(output: string, readmeFile: string): Promise<void> {
  const started = Date.now();
  const savedRuns = existsSync(SAVED_RUNS_FILE) ? (JSON.parse(readFileSync(SAVED_RUNS_FILE, "utf8")) as SavedRuns) : {};
  const docs = await loadDocsSite(output, readmeFile, savedRuns);
  const site: SiteInfo = {
    url: withSlash(process.env.DOCS_SITE_URL ?? DEFAULT_SITE_URL),
    name: "lunarsolve",
    description: "A small language and notebook for exact math: fractions, algebra, calculus, logic, plots and circuits. It runs in the browser.",
  };
  const write = (path: string, text: string) => {
    const file = join(output, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, text);
  };
  const inDocs = (path: string) => `${DOCS_FOLDER}/${path}`;

  write(inDocs("index.html"), renderDocsHome(site, docs));
  write(inDocs("guide/index.html"), renderGuidePage(site, docs));
  write(inDocs("guide.md"), writeGuideMarkdown(docs));
  write(inDocs("examples/index.html"), renderExampleIndex(site, docs));
  write(inDocs("functions/index.html"), renderFunctionIndex(site, docs));
  for (const page of docs.examples) {
    write(inDocs(`${page.path}/index.html`), renderExamplePage(site, docs, page));
    write(inDocs(`${page.path}.md`), writeExampleMarkdown(page));
  }
  for (const page of docs.functions) {
    write(inDocs(`${page.path}/index.html`), renderFunctionPage(site, docs, page));
    write(inDocs(`${page.path}.md`), writeFunctionMarkdown(page));
  }
  write("llms.txt", writeLlmsIndex(site, docs));
  write("llms-full.txt", writeLlmsFull(site, docs));
  write("AGENTS.md", writeAgentsFile(site, readmeFile));
  write("sitemap.xml", writeSitemap(site, docs));
  write("robots.txt", writeRobots(site));

  const pages = [...docs.examples.map((page) => ({ name: page.sample.title, run: page.run })), ...docs.functions.filter((page) => page.doc.example).map((page) => ({ name: page.doc.name, run: page.run }))];
  const unsaved = pages.filter(({ run }) => run === null).length;
  console.log(`docs site: ${docs.examples.length} examples, ${docs.functions.length} functions, in ${((Date.now() - started) / 1000).toFixed(1)} s`);
  if (unsaved > 0) console.log(`docs site: ${unsaved} examples have no saved results, so their Markdown has none. npm run docs:results saves them.`);
}

function withSlash(url: string): string {
  return url.endsWith("/") ? url : `${url}/`;
}
