// The HTML of every docs page. Each page holds its text (title, explanation, code, signature, parameters) and the
// formulas that the build computed, rendered with KaTeX. In the browser, docs.js runs the code again with the
// engine and draws every result, pictures included, with the notebook's views.

import katex from "katex";

import { encodeSheetHash } from "../../src/notebook/sheet_link.ts";
import { isTextSource, readTextSource } from "../../src/text/text_source.ts";
import { renderRichText } from "./rich_text_html.ts";
import { RunOutputKind, type DocsSite, type ExamplePage, type ExampleRun, type FunctionPage, type GroupOf, type PictureKind, type RunOutput } from "./site_sources.ts";

/** The folder of the docs, under the root of the site where the notebook is. */
export const DOCS_FOLDER = "docs";

export interface SiteInfo {
  /** The address of the notebook, with a slash at the end. Canonical links and llms.txt use it. */
  url: string;
  name: string;
  /** One sentence: what lunarsolve is. */
  description: string;
}

/** The part of the site a page belongs to. Its value is also its folder under docs/, but for the home. */
const DocsSection = { Guide: "guide", Examples: "examples", Functions: "functions", Home: "home" } as const;
type DocsSection = (typeof DocsSection)[keyof typeof DocsSection];

/** The links of the top bar, with their names. */
const TOP_LINKS: [DocsSection, string][] = [[DocsSection.Guide, "Guide"], [DocsSection.Examples, "Examples"], [DocsSection.Functions, "Functions"]];

interface PageParts {
  /** From the docs folder, without a slash at either end. Empty for the docs home. */
  path: string;
  title: string;
  description: string;
  section: DocsSection;
  side: string;
  main: string;
  /** The cells that "Open in notebook" loads. None: it opens an empty notebook. */
  notebookCells: string[] | null;
  structuredData: object;
  /** Example, function and guide pages have a Markdown copy next to their folder. */
  hasMarkdown?: boolean;
}

export function renderExamplePage(site: SiteInfo, docs: DocsSite, page: ExamplePage): string {
  const { sample } = page;
  const root = findRoot(page.path);
  const functions = page.functions.map((used) => `<a href="${root}${DOCS_FOLDER}/${used.path}/"><code>${escapeHtml(used.doc.name)}</code></a>`);
  const main = `${renderCrumbs(root, [["Examples", "examples/"], [page.group.name, `examples/#${page.group.slug}`]])}
<h1>${escapeHtml(sample.title)}</h1>
${sample.summary ? `<p class="docs-summary">${escapeHtml(sample.summary)}</p>` : ""}
${renderRunBlock(root, page.cells, page.run)}
<div class="docs-meta">${functions.length ? `<span>Functions: ${functions.join(" ")}</span>` : ""}<a class="docs-md" href="../${page.slug}.md">as Markdown</a></div>
${renderNeighbors(root, page)}`;
  return renderPage(site, {
    path: page.path,
    title: `${sample.title}: ${page.group.name} example`,
    description: sample.summary ?? `${sample.title}, an example of ${page.group.name} in lunarsolve.`,
    section: DocsSection.Examples,
    side: renderSide(root, "Examples", docs.exampleGroups, page.group, page.path, (example) => example.sample.title),
    main,
    notebookCells: page.cells,
    structuredData: {
      "@context": "https://schema.org", "@type": "SoftwareSourceCode", name: sample.title, description: sample.summary,
      programmingLanguage: "lunarsolve", text: sample.source, url: `${site.url}${DOCS_FOLDER}/${page.path}/`,
    },
    hasMarkdown: true,
  });
}

export function renderFunctionPage(site: SiteInfo, docs: DocsSite, page: FunctionPage): string {
  const { doc } = page;
  const root = findRoot(page.path);
  const parameters = doc.parameters.length === 0 ? "" : `<table class="docs-parameters">${doc.parameters
    .map((parameter) => `<tr><td><code>${escapeHtml(parameter.name)}</code></td><td>${escapeHtml(parameter.text)}</td></tr>`).join("")}</table>`;
  const example = doc.example ? `<h2>Example</h2>\n${renderRunBlock(root, page.cells, page.run)}` : "";
  const users = page.examples.length === 0 ? "" : `<h2>Examples that call ${escapeHtml(doc.name)}</h2>
<ul class="docs-list">${page.examples.map((user) => `<li><a href="${root}${DOCS_FOLDER}/${user.path}/">${escapeHtml(user.sample.title)}</a>${user.sample.summary ? `<span class="docs-list-note">${escapeHtml(user.sample.summary)}</span>` : ""}</li>`).join("")}</ul>`;
  const main = `${renderCrumbs(root, [["Functions", "functions/"], [page.group.name, `functions/#${page.group.slug}`]])}
<h1><code>${escapeHtml(doc.signature)}</code></h1>
<p class="docs-summary">${escapeHtml(doc.summary)}</p>
${parameters}
${example}
${users}
<div class="docs-meta"><a class="docs-md" href="../${page.slug}.md">as Markdown</a></div>`;
  return renderPage(site, {
    path: page.path,
    title: `${doc.name}: ${doc.summary}`,
    description: `${doc.signature}. ${doc.summary}`,
    section: DocsSection.Functions,
    side: renderSide(root, "Functions", docs.functionGroups, page.group, page.path, (fn) => fn.doc.name, true),
    main,
    notebookCells: doc.example ? page.cells : null,
    structuredData: {
      "@context": "https://schema.org", "@type": "TechArticle", headline: doc.signature, description: doc.summary,
      url: `${site.url}${DOCS_FOLDER}/${page.path}/`,
    },
    hasMarkdown: true,
  });
}

export function renderExampleIndex(site: SiteInfo, docs: DocsSite): string {
  const root = findRoot("examples");
  const groups = docs.exampleGroups.map((group) => `<section class="docs-group" id="${group.slug}"><h2>${escapeHtml(group.name)}</h2>
<ul class="docs-list">${group.pages.map((page) => `<li><a href="${page.group.slug}/${page.slug}/">${escapeHtml(page.sample.title)}</a>${page.sample.summary ? `<span class="docs-list-note">${escapeHtml(page.sample.summary)}</span>` : ""}</li>`).join("")}</ul></section>`);
  return renderPage(site, {
    path: "examples",
    title: "Examples",
    description: `${docs.examples.length} examples of lunarsolve, in ${docs.exampleGroups.length} groups. Every example runs alone.`,
    section: DocsSection.Examples,
    side: renderGroupLinks("Examples", docs.exampleGroups),
    main: `<h1>Examples</h1>\n<p>${docs.examples.length} examples in ${docs.exampleGroups.length} groups. Every example runs alone, and the Samples pane of the notebook holds the same ones.</p>\n${groups.join("\n")}`,
    notebookCells: null,
    structuredData: { "@context": "https://schema.org", "@type": "CollectionPage", name: "lunarsolve examples", url: `${site.url}${DOCS_FOLDER}/examples/` },
  }).replaceAll(`href="${root}${DOCS_FOLDER}/examples/#`, 'href="#');
}

export function renderFunctionIndex(site: SiteInfo, docs: DocsSite): string {
  const groups = docs.functionGroups.map((group) => `<section class="docs-group" id="${group.slug}"><h2>${escapeHtml(group.name)}</h2>
<div class="docs-functions">${group.pages.map((page) => `<a href="${page.slug}/" title="${escapeHtml(page.doc.summary)}">${escapeHtml(page.doc.name)}</a>`).join("")}</div></section>`);
  return renderPage(site, {
    path: "functions",
    title: "Functions",
    description: `The ${docs.functions.length} functions of lunarsolve, with their parameters and an example.`,
    section: DocsSection.Functions,
    side: renderGroupLinks("Functions", docs.functionGroups),
    main: `<h1>Functions</h1>\n<p>${docs.functions.length} functions in ${docs.functionGroups.length} groups. Each page gives the parameters, an example, and the examples that call the function.</p>\n${groups.join("\n")}`,
    notebookCells: null,
    structuredData: { "@context": "https://schema.org", "@type": "CollectionPage", name: "lunarsolve functions", url: `${site.url}${DOCS_FOLDER}/functions/` },
  });
}

export function renderGuidePage(site: SiteInfo, docs: DocsSite): string {
  const root = findRoot("guide");
  const { guide } = docs;
  const sections = guide.sections.map((section) => `<h2 id="${section.slug}">${escapeHtml(section.title)}</h2>\n${renderRunBlock(root, section.cells, null)}`);
  return renderPage(site, {
    path: "guide",
    title: "The language",
    description: "A tour of the lunarsolve language: exact numbers, algebra, equations, calculus, logic, sets, plots and more.",
    section: DocsSection.Guide,
    side: `<h2>The language</h2><ul>${guide.sections.map((section) => `<li><a href="#${section.slug}">${escapeHtml(section.title)}</a></li>`).join("")}</ul>`,
    main: `<h1>The language</h1>
${renderMarkdown(guide.intro)}
${sections.join("\n")}
<h2 id="notes">Notes</h2>
${renderMarkdown(guide.notes)}
<div class="docs-meta"><a class="docs-md" href="../guide.md">as Markdown</a></div>`,
    notebookCells: null,
    structuredData: { "@context": "https://schema.org", "@type": "TechArticle", headline: "The lunarsolve language", url: `${site.url}${DOCS_FOLDER}/guide/` },
    hasMarkdown: true,
  });
}

export function renderDocsHome(site: SiteInfo, docs: DocsSite): string {
  const root = findRoot("");
  const links: [string, string, string][] = [
    ["guide/", "The language", "A tour of the language, block by block."],
    ["examples/", "Examples", `${docs.examples.length} examples in ${docs.exampleGroups.length} groups.`],
    ["functions/", "Functions", `${docs.functions.length} functions, with their parameters.`],
  ];
  return renderPage(site, {
    path: "",
    title: "Documentation",
    description: site.description,
    section: DocsSection.Home,
    side: `<h2>Documentation</h2><ul>${links.map(([href, name]) => `<li><a href="${href}">${name}</a></li>`).join("")}</ul>`,
    main: `<h1>lunarsolve documentation</h1>
<p class="docs-summary">${escapeHtml(site.description)}</p>
<ul class="docs-list">${links.map(([href, name, note]) => `<li><a href="${href}">${name}</a><span class="docs-list-note">${note}</span></li>`).join("")}</ul>
<p>For language models: <a href="${root}llms.txt">llms.txt</a> lists every page as Markdown, and <a href="${root}llms-full.txt">llms-full.txt</a> holds all of them in one file. <a href="${root}AGENTS.md">AGENTS.md</a> tells an agent how to run lunarsolve.</p>`,
    notebookCells: null,
    structuredData: { "@context": "https://schema.org", "@type": "WebSite", name: site.name, url: site.url, description: site.description },
  });
}

function renderPage(site: SiteInfo, parts: PageParts): string {
  const root = findRoot(parts.path);
  const url = `${site.url}${DOCS_FOLDER}/${parts.path ? `${parts.path}/` : ""}`;
  const notebook = parts.notebookCells === null ? root : `${root}${encodeSheetHash(parts.notebookCells)}`;
  const navigation = TOP_LINKS.map(([section, name]) =>
    `<a href="${root}${DOCS_FOLDER}/${section}/"${parts.section === section ? ' aria-current="page"' : ""}>${name}</a>`);
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(parts.title)} | ${escapeHtml(site.name)}</title>
<meta name="description" content="${escapeHtml(parts.description)}">
<link rel="canonical" href="${url}">
${parts.hasMarkdown ? `<link rel="alternate" type="text/markdown" href="${url.replace(/\/$/, "")}.md">\n` : ""}<meta property="og:title" content="${escapeHtml(parts.title)}">
<meta property="og:description" content="${escapeHtml(parts.description)}">
<meta property="og:url" content="${url}">
<meta property="og:type" content="article">
<link rel="stylesheet" href="${root}docs.css">
<script type="module" src="${root}docs.js"></script>
<script type="application/ld+json">${JSON.stringify(parts.structuredData).replaceAll("<", "\\u003c")}</script>
</head>
<body>
<header class="docs-top"><div class="docs-top-row"><a class="docs-name" href="${root}${DOCS_FOLDER}/">${escapeHtml(site.name)}</a><nav>${navigation.join("")}</nav><a class="docs-open" href="${notebook}">${parts.notebookCells === null ? "Open the notebook" : "Open in notebook"}</a></div></header>
<div class="docs-body">
<aside class="docs-side">${parts.side}</aside>
<main class="docs-main">
${parts.main}
</main>
</div>
</body>
</html>
`;
}

/**
 * The cells, with "Open in notebook": the code of each one, then the results that the build computed, as formulas in
 * KaTeX and a box of the right size for each picture. docs.js replaces them with the engine's results.
 */
function renderRunBlock(root: string, cells: string[], run: ExampleRun | null): string {
  return `<div class="run">
<div class="run-tools"><a href="${root}${encodeSheetHash(cells)}">Open in notebook</a></div>
<div class="run-cells">
${cells.map((source, index) => renderCell(source, run, index)).join("\n")}
</div>
</div>`;
}

function renderCell(source: string, run: ExampleRun | null, index: number): string {
  if (isTextSource(source)) {
    return `<div class="run-cell"><pre class="run-source" hidden>${escapeHtml(source)}</pre><div class="text-view">${renderRichText(readTextSource(source))}</div></div>`;
  }
  const outputs = run === null ? `<div class="run-waiting short">Loading the engine…</div>` : (run.cells[index] ?? []).map(renderOutput).join("");
  const error = run?.error && index === run.cells.length - 1 ? `<div class="error" role="alert">${escapeHtml(run.error)}</div>` : "";
  return `<div class="run-cell"><pre class="run-source">${escapeHtml(source)}</pre><div class="run-outputs">${outputs}${error}</div></div>`;
}

function renderOutput(output: RunOutput): string {
  if (output.kind === RunOutputKind.Formula) return `<div class="formula"><div class="formula-body">${renderLatex(output.latex)}</div></div>`;
  if (output.kind === RunOutputKind.Text) return `<div class="output-text">${escapeHtml(output.text)}</div>`;
  return `<div class="run-waiting">Loading the engine to draw the ${escapeHtml(describePicture(output.of))}…</div>`;
}

/** Every kind of picture has a name: a new kind of output fails the type check until it gets one. */
const PICTURE_NAMES: Record<PictureKind, string> = {
  plot: "plot", image: "image", sound: "sound", geometry: "figure", schematic: "circuit", scope: "scope", bode: "Bode plot",
  quantum: "quantum circuit", bars: "bar chart", search: "map", life: "automaton", bitplot: "picture",
};

function describePicture(kind: PictureKind): string {
  return PICTURE_NAMES[kind];
}

function renderLatex(latex: string): string {
  try {
    return katex.renderToString(latex, { displayMode: true, throwOnError: true, output: "html" });
  } catch {
    return `<code>${escapeHtml(latex)}</code>`;
  }
}

function renderCrumbs(root: string, crumbs: [name: string, href: string][]): string {
  return `<nav class="docs-crumbs" aria-label="Breadcrumbs">${crumbs.map(([name, href]) => `<a href="${root}${DOCS_FOLDER}/${href}">${escapeHtml(name)}</a>`).join(" › ")}</nav>`;
}

/** The pages of the current group, and the other groups as links to their part of the index. */
function renderSide<Page extends { path: string }>(root: string, heading: string, groups: GroupOf<Page>[], current: GroupOf<Page>, currentPath: string, name: (page: Page) => string, isCode = false): string {
  const index = heading.toLowerCase();
  const pages = current.pages.map((page) => {
    const label = isCode ? `<code>${escapeHtml(name(page))}</code>` : escapeHtml(name(page));
    return `<li><a href="${root}${DOCS_FOLDER}/${page.path}/"${page.path === currentPath ? ' aria-current="page"' : ""}>${label}</a></li>`;
  });
  const others = groups.filter((group) => group !== current).map((group) => `<li><a href="${root}${DOCS_FOLDER}/${index}/#${group.slug}">${escapeHtml(group.name)}</a></li>`);
  return `<h2>${escapeHtml(current.name)}</h2><ul>${pages.join("")}</ul><h2>All ${index}</h2><ul>${others.join("")}</ul>`;
}

function renderGroupLinks<Page>(heading: string, groups: GroupOf<Page>[]): string {
  return `<h2>${escapeHtml(heading)}</h2><ul>${groups.map((group) => `<li><a href="#${group.slug}">${escapeHtml(group.name)}</a></li>`).join("")}</ul>`;
}

function renderNeighbors(root: string, page: ExamplePage): string {
  const pages = page.group.pages;
  const at = pages.indexOf(page);
  const before = pages[at - 1];
  const after = pages[at + 1];
  if (!before && !after) return "";
  const link = (other: ExamplePage | undefined, label: string) => other ? `<a href="${root}${DOCS_FOLDER}/${other.path}/">${label} ${escapeHtml(other.sample.title)}</a>` : "<span></span>";
  return `<nav class="docs-neighbors" aria-label="More in ${escapeHtml(page.group.name)}">${link(before, "←")}${link(after, "→")}</nav>`;
}

/** The README notes: paragraphs with `code`. Lines of one paragraph join. */
function renderMarkdown(markdown: string): string {
  return markdown.split(/\n\s*\n/).filter((block) => block.trim() !== "").map((block) => {
    const text = escapeHtml(block.replace(/\s*\n\s*/g, " ").trim()).replace(/`([^`]+)`/g, "<code>$1</code>");
    return `<p>${text}</p>`;
  }).join("\n");
}

/** `../` up to the root of the site, from the folder of a page under the docs folder. */
function findRoot(path: string): string {
  const depth = 1 + (path === "" ? 0 : path.split("/").length);
  return "../".repeat(depth);
}

export function escapeHtml(text: string): string {
  return text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");
}
