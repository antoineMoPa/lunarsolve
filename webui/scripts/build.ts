// Bundles the page. Two kinds of build:
//   node scripts/build.ts [folder]            for `lunarsolve --web` (crates/page/build.rs runs it). The folder is dist/ by default.
//   node scripts/build.ts --static [folder]   a static site that runs the engine as wasm. The folder is dist-static/ by default.
//                                             Needs cargo, the wasm32-unknown-unknown target and wasm-bindgen-cli.

import { build } from "esbuild";
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { SAMPLES } from "../src/samples/sample_list.ts";
import { writeDocsSite } from "./docs_site/write_docs_site.ts";
import { writeSheetPages } from "./sheet_pages.ts";

const root = fileURLToPath(new URL("..", import.meta.url));
const [firstArgument, secondArgument] = process.argv.slice(2);
const isStatic = firstArgument === "--static";
const output = (isStatic ? secondArgument : firstArgument) ?? `${root}/${isStatic ? "dist-static" : "dist"}`;

function buildWasmEngine(folder: string): void {
  const crate = `${root}/../wasm`;
  execFileSync("cargo", ["build", "--release"], { cwd: crate, stdio: "inherit" });
  execFileSync("wasm-bindgen", [
    "--target", "web", "--no-typescript", "--out-name", "lunarsolve_wasm", "--out-dir", folder,
    `${crate}/target/wasm32-unknown-unknown/release/lunarsolve_wasm.wasm`,
  ], { stdio: "inherit" });
}

mkdirSync(output, { recursive: true });
await build({
  entryPoints: isStatic
    ? { app: `${root}/src/main.ts`, engine_worker: `${root}/src/engine/engine_worker.ts`, docs: `${root}/src/embed/docs_page.ts` }
    : { app: `${root}/src/main.ts` },
  outdir: output,
  bundle: true,
  format: "esm",
  // The static site loads netlistsvg (and ELK, ~1.3 MB) in its own file, only when a circuit is drawn.
  // lunarsolve --web serves app.js alone, so there it stays in app.js.
  splitting: isStatic,
  target: "es2022",
  minify: true,
  logLevel: "warning",
  define: { ENGINE_KIND: JSON.stringify(isStatic ? "wasm" : "http") },
  // Every current browser reads woff2, so the other font formats are left out.
  loader: { ".woff2": "dataurl", ".woff": "empty", ".ttf": "empty", ".svg": "text" },
  // The browser build of ELK, with no web worker and no node modules. An alias resolves from absWorkingDir, so netlistsvg
  // gets our newer ELK (it keeps cell order), not the old one it lists.
  alias: { elkjs: "elkjs/lib/elk.bundled.js" },
  absWorkingDir: root,
});
copyFileSync(`${root}/src/index.html`, `${output}/index.html`);
if (isStatic) {
  buildWasmEngine(output);
  writeSheetPages(`${root}/sheets`, output);
  // The docs pages run the engine of this build, and the build reads the docs from it.
  await writeDocsSite(output, `${root}/../README.md`);
} else {
  // The MCP server of lunarsolve --web gives the samples to assistants.
  writeFileSync(`${output}/samples.json`, JSON.stringify(SAMPLES));
}
