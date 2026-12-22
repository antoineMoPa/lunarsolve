// The files for language models and search engines: a Markdown copy of every page, llms.txt, llms-full.txt,
// AGENTS.md, sitemap.xml and robots.txt. The results in the Markdown come from the engine, run by the build.

import { readFileSync } from "node:fs";

import { DOCS_FOLDER, type SiteInfo } from "./html_pages.ts";
import { isTextSource, readTextSource } from "../../src/text/text_source.ts";
import { RunOutputKind, type DocsSite, type ExamplePage, type ExampleRun, type FunctionPage } from "./site_sources.ts";

export function writeExampleMarkdown(page: ExamplePage): string {
  const { sample } = page;
  const functions = page.functions.map((used) => `[${used.doc.name}](../../functions/${used.slug}.md)`);
  return `# ${sample.title}

${sample.summary ?? ""}

${writeCodeAndResults(page.cells, page.run)}
${functions.length ? `Functions: ${functions.join(", ")}\n` : ""}`.replace(/\n{3,}/g, "\n\n");
}

export function writeFunctionMarkdown(page: FunctionPage): string {
  const { doc } = page;
  const parameters = doc.parameters.map((parameter) => `- \`${parameter.name}\`: ${parameter.text}`).join("\n");
  const example = doc.example ? `## Example\n\n${writeCodeAndResults(page.cells, page.run)}` : "";
  const users = page.examples.map((user) => `- [${user.sample.title}](../examples/${user.group.slug}/${user.slug}.md)`).join("\n");
  return `# ${doc.name}

\`${doc.signature}\`

${doc.summary}

${parameters}

${example}
${users ? `## Examples that call ${doc.name}\n\n${users}\n` : ""}`.replace(/\n{3,}/g, "\n\n");
}

export function writeGuideMarkdown(docs: DocsSite): string {
  const { guide } = docs;
  const sections = guide.sections.map((section) => `## ${section.title}\n\n\`\`\`\n${section.source}\n\`\`\``);
  return `# The lunarsolve language\n\n${guide.intro ? `${guide.intro}\n\n` : ""}Each line ends with its result as a comment.\n\n${sections.join("\n\n")}\n\n## Notes\n\n${guide.notes}\n`;
}

/** The index of llmstxt.org: a title, a summary, then links to every Markdown page. */
export function writeLlmsIndex(site: SiteInfo, docs: DocsSite): string {
  const base = `${site.url}${DOCS_FOLDER}`;
  const exampleGroups = docs.exampleGroups.map((group) => `### ${group.name}\n\n${group.pages.map((page) =>
    `- [${page.sample.title}](${base}/${page.path}.md)${page.sample.summary ? `: ${page.sample.summary}` : ""}`).join("\n")}`);
  const functionGroups = docs.functionGroups.map((group) => `### ${group.name}\n\n${group.pages.map((page) =>
    `- [${page.doc.name}](${base}/${page.path}.md): ${page.doc.summary}`).join("\n")}`);
  return `# ${site.name}

> ${site.description}

The notebook runs in the browser at ${site.url}. A cell holds code; \`unknown x\` declares a symbol, \`==\` writes an equation, lists start at 1, and blocks end with \`end\`.

## Guide

- [The language](${base}/guide.md): a tour of the language, with the result of each line

## Examples

${exampleGroups.join("\n\n")}

## Functions

${functionGroups.join("\n\n")}

## Optional

- [Everything in one file](${site.url}llms-full.txt)
- [For agents: how to run lunarsolve](${site.url}AGENTS.md)
`;
}

export function writeLlmsFull(site: SiteInfo, docs: DocsSite): string {
  return [
    `# ${site.name}\n\n> ${site.description}`,
    writeGuideMarkdown(docs),
    "# Examples",
    ...docs.examples.map((page) => writeExampleMarkdown(page).replace(/^# /, `## ${page.group.name}: `)),
    "# Functions",
    ...docs.functions.map((page) => writeFunctionMarkdown(page).replace(/^# /, "## ").replace(/^## (Example|Examples that call)/gm, "### $1")),
  ].join("\n\n");
}

/**
 * For agents that use lunarsolve. The text comes from the README: how to run it, and how to connect an agent.
 * The rules of the language come from the instructions that the MCP server gives.
 */
export function writeAgentsFile(site: SiteInfo, readmeFile: string): string {
  const readme = readFileSync(readmeFile, "utf8");
  const readSection = (heading: string) => (readme.split(`\n## ${heading}\n`)[1] ?? "").split("\n## ")[0]!.trim();
  return `# lunarsolve, for agents

${site.description}

## Read the documentation

- ${site.url}llms.txt lists every page as Markdown.
- ${site.url}llms-full.txt holds the language, every example and every function in one file.

## Run it

${readSection("Use")}

## Connect an agent

${readSection("Connect an agent")}
`;
}

export function writeSitemap(site: SiteInfo, docs: DocsSite): string {
  const paths = ["", "guide", "examples", "functions", ...docs.examples.map((page) => page.path), ...docs.functions.map((page) => page.path)];
  const urls = [site.url, ...paths.map((path) => `${site.url}${DOCS_FOLDER}/${path ? `${path}/` : ""}`)];
  return `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls.map((url) => `<url><loc>${url}</loc></url>`).join("\n")}
</urlset>
`;
}

export function writeRobots(site: SiteInfo): string {
  return `User-agent: *\nAllow: /\n\nSitemap: ${site.url}sitemap.xml\n`;
}

/** Each cell, with its results after it. */
function writeCodeAndResults(cells: string[], run: ExampleRun | null): string {
  return cells.map((source, index) => {
    if (isTextSource(source)) return `${readTextSource(source)}\n`;
    const results = (run?.cells[index] ?? []).map((output) =>
      output.kind === RunOutputKind.Picture ? `(a ${output.of}: the page draws it)` : output.text);
    if (run?.error && index === run.cells.length - 1) results.push(`Error: ${run.error}`);
    return `\`\`\`\n${source}\n\`\`\`\n${results.length > 0 ? `\nResult:\n\n\`\`\`\n${results.join("\n")}\n\`\`\`\n` : ""}`;
  }).join("\n");
}
