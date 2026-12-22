// The text cells of an example, as HTML: the same Markdown and LaTeX as in the notebook (src/text/text_view.ts).

import katex from "katex";

import { parseRichText, type Block, type Inline } from "../../src/text/rich_text.ts";
import { escapeHtml } from "./html_pages.ts";

export function renderRichText(text: string): string {
  return parseRichText(text).map(renderBlock).join("");
}

function renderBlock(block: Block): string {
  if (block.kind === "formula") return `<div class="text-formula">${renderFormula(block.latex, true)}</div>`;
  if (block.kind === "list") {
    const items = block.items.map((parts) => `<li>${renderParts(parts)}</li>`).join("");
    return block.start === null ? `<ul>${items}</ul>` : `<ol start="${block.start}">${items}</ol>`;
  }
  // The page has its own h1 and h2.
  const tag = block.kind === "paragraph" ? "p" : "h3";
  return `<${tag}>${renderParts(block.parts)}</${tag}>`;
}

function renderParts(parts: Inline[]): string {
  return parts.map((part) => {
    if (part.kind === "text") return escapeHtml(part.text);
    if (part.kind === "code") return `<code>${escapeHtml(part.text)}</code>`;
    if (part.kind === "formula") return renderFormula(part.text, false);
    if (part.kind === "link") return `<a href="${escapeHtml(part.url)}">${renderParts(part.parts)}</a>`;
    const tag = part.kind === "bold" ? "strong" : "em";
    return `<${tag}>${renderParts(part.parts)}</${tag}>`;
  }).join("");
}

function renderFormula(latex: string, displayMode: boolean): string {
  try {
    return katex.renderToString(latex, { displayMode, throwOnError: true, output: "html" });
  } catch {
    return `<code>${escapeHtml(latex)}</code>`;
  }
}
