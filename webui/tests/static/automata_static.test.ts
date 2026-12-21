// Automata, life and bitplot in the static build (WebAssembly). SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer, type Server } from "node:http";
import { extname, join, normalize } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

const site = fileURLToPath(new URL("../../dist-static/", import.meta.url));
const SUB_PATH = "/lunarsolve/";
const TYPES: Record<string, string> = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm",
};
let server: Server | undefined;
let browser: Browser | undefined;
let page: Page;
const problems: string[] = [];
const requestedUrls: string[] = [];

before(async () => {
  server = createServer(async (request, response) => {
    const path = new URL(request.url ?? "/", "http://localhost").pathname;
    requestedUrls.push(path);
    if (!path.startsWith(SUB_PATH)) return void response.writeHead(404).end("outside of the sub-path");
    const name = normalize(path.slice(SUB_PATH.length) || "index.html");
    try {
      const body = await readFile(join(site, name));
      response.writeHead(200, { "content-type": TYPES[extname(name)] ?? "application/octet-stream" }).end(body);
    } catch {
      response.writeHead(404).end("not found");
    }
  });
  await new Promise<void>((resolve) => server!.listen(0, "127.0.0.1", resolve));
  const { port } = server.address() as { port: number };
  browser = await chromium.launch({ channel: "chromium-headless-shell", args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  page = await browser.newPage({ viewport: { width: 1000, height: 900 } });
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.on("dialog", (dialog) => void dialog.accept());
  await page.goto(`http://127.0.0.1:${port}${SUB_PATH}`);
});

after(async () => {
  await browser?.close();
  server?.close();
});

const newInput = () => page.locator(".new-input textarea");
const cells = () => page.locator(".cell");

async function runSource(source: string): Promise<Locator> {
  const count = await cells().count();
  await newInput().fill(source);
  await newInput().press("Enter");
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected, count + 1, { timeout: 30000 });
  return cells().nth(count);
}

async function takeScreenshot(name: string): Promise<void> {
  await page.waitForTimeout(250);
  if (process.env.SCREENSHOTS) await page.screenshot({ path: join(process.env.SCREENSHOTS, `static_automata_${name}.png`) });
}

/** Copies a canvas into a 2D one to count its colors. */
const countColors = (cell: Locator, selector: string) => cell.locator(selector).evaluate((canvas: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = canvas.width;
  copy.height = canvas.height;
  const context = copy.getContext("2d")!;
  context.drawImage(canvas, 0, 0);
  return new Set(new Uint32Array(context.getImageData(0, 0, copy.width, copy.height).data.buffer)).size;
});

test("runs // and the bit functions in the page", async () => {
  const cell = await runSource("[7 // 2, xor(12, 10)]");
  assert.match((await cell.locator(".katex-mathml").textContent()) ?? "", /\[3,\s+6\]/);
});

test("draws an automaton, a life and a bit plot", async () => {
  const automaton = await runSource("automaton(30)");
  assert.equal(await automaton.locator("canvas.output-image").count(), 1);
  await takeScreenshot("automaton");
  const life = await runSource("life(\"glider\")");
  await life.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  assert.ok((await life.locator("canvas.life-canvas").evaluate((canvas: HTMLElement) => Number(canvas.dataset.generation))) > 0, "life runs");
  assert.ok(await countColors(life, "canvas.life-canvas") >= 3);
  await takeScreenshot("life");
  const bits = await runSource("bitplot(xor(i, j) < mod(t, 256))");
  await bits.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  assert.ok(await countColors(bits, "canvas.bitplot-canvas") >= 2);
  await takeScreenshot("bitplot");
});

test("loads only relative URLs and has no errors", () => {
  assert.deepEqual(problems, []);
  assert.deepEqual(requestedUrls.filter((path) => !path.startsWith(SUB_PATH)), []);
});
