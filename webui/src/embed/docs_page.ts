// The script of every docs page (docs.js). The page already holds its text: this script runs each code block
// with the wasm engine and draws the results with the notebook's views, in the light theme.

import "katex/dist/katex.min.css";
import "../notebook/outputs.css";
import "../automata/automata.css";
import "../quantum/quantum.css";
import "../circuits/circuits.css";
import "../geometry/geometry.css";
import "../search/search.css";
import "../text/text.css";
import "./docs_site.css";

import type { EngineSession } from "../engine/engine_client.ts";
import { WasmEngine } from "../engine/wasm_engine.ts";
import { PlotThemeName, usePlotTheme } from "../plots/plot_colors.ts";
import { ExampleBlock } from "./example_block.ts";

usePlotTheme(PlotThemeName.Light);

// docs.js sits next to the engine files, at the root of the site.
const engine = new WasmEngine(new URL(".", import.meta.url), false);
let session: Promise<EngineSession> | null = null;

/** Every block of the page shares one session, so a page with several blocks starts one engine. */
function openPageSession(): Promise<EngineSession> {
  session ??= engine.openSession();
  session.catch(() => (session = null));
  return session;
}

async function runPageBlocks(): Promise<void> {
  const blocks = [...document.querySelectorAll<HTMLElement>(".run")].map((element) => new ExampleBlock(element, openPageSession));
  // In order: a later block of the guide can use the variables of an earlier one.
  for (const block of blocks) await block.runCells();
}

void runPageBlocks();
