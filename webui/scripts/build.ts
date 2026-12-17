// Bundles the page. lunarsolve contains the result: vm/build.rs runs this with the folder to fill.
//   node scripts/build.ts [folder]      the folder is dist/ by default

import { build } from "esbuild";
import { copyFileSync, mkdirSync } from "node:fs";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const output = process.argv[2] ?? `${root}/dist`;

mkdirSync(output, { recursive: true });
await build({
  entryPoints: { app: `${root}/src/main.ts` },
  outdir: output,
  bundle: true,
  format: "esm",
  target: "es2022",
  minify: true,
  logLevel: "warning",
  // Every current browser reads woff2, so the other font formats are left out.
  loader: { ".woff2": "dataurl", ".woff": "empty", ".ttf": "empty" },
});
copyFileSync(`${root}/src/index.html`, `${output}/index.html`);
