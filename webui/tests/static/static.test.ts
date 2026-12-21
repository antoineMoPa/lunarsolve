// Uses dist-static/ (npm run build:static) in Chrome, served by a plain static server under a
// sub-path, like GitHub Pages. SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer, type Server } from "node:http";
import { extname, join, normalize } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { readSheetCells } from "../../scripts/sheet_pages.ts";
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
    const name = normalize(path.slice(SUB_PATH.length).replace(/(^|\/)$/, "$1index.html"));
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
  if (process.env.SCREENSHOTS) await page.screenshot({ path: join(process.env.SCREENSHOTS, `static_${name}.png`) });
}

/** Copies a canvas into a 2D one to count its colors. */
const countColors = (cell: Locator) => cell.locator("canvas").first().evaluate((canvas: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = canvas.width;
  copy.height = canvas.height;
  const context = copy.getContext("2d")!;
  context.drawImage(canvas, 0, 0);
  const { data } = context.getImageData(0, 0, copy.width, copy.height);
  return new Set(new Uint32Array(data.buffer)).size;
});

test("calculates exactly in the page", async () => {
  const cell = await runSource("1/3 + 1/6");
  await cell.locator(".katex-mathml", { hasText: "1" }).waitFor({ state: "attached" });
  assert.match(await cell.locator(".katex-mathml").first().textContent() ?? "", /1\s*2/);
  await takeScreenshot("calculation");
});

test("shows the docs of help name, from the wasm engine", async () => {
  const cell = await runSource("help derive");
  assert.match(await cell.locator(".output-text").textContent() ?? "", /^derive\(formula, unknown\)/);
  await page.waitForFunction(() => document.querySelector(".docs-signature")?.textContent === "derive(formula, unknown)");
  assert.ok(await page.locator(".docs-chip").count() > 100);
});

test("draws a curve", async () => {
  await runSource("unknown x");
  const cell = await runSource("plot(sin(x))");
  await page.waitForTimeout(500);
  await cell.scrollIntoViewIfNeeded();
  assert.equal(await cell.locator(".plot-message:not([hidden])").count(), 0);
  assert.ok(await countColors(cell) > 2);
  await takeScreenshot("curve");
});

/** A hash of the pixels of a canvas, to see that two frames differ. */
const hashCanvas = (cell: Locator) => cell.locator("canvas").first().evaluate((canvas: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = canvas.width;
  copy.height = canvas.height;
  const context = copy.getContext("2d")!;
  context.drawImage(canvas, 0, 0);
  const { data } = context.getImageData(0, 0, copy.width, copy.height);
  let hash = 0;
  for (let index = 0; index < data.length; index += 4) hash = (Math.imul(hash, 31) + (data[index]! ^ (data[index + 1]! << 8) ^ (data[index + 2]! << 16))) | 0;
  return hash;
});

test("animates a curve with t", async () => {
  await runSource("unknown t");
  const cell = await runSource("plot(sin(2x + t))");
  await cell.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  await cell.getByRole("button", { name: "Pause" }).click();
  const showAt = async (part: number) => {
    await cell.locator(".player input").evaluate((slider: HTMLInputElement, value) => {
      slider.value = String(value);
      slider.dispatchEvent(new Event("input"));
    }, part);
    await page.waitForTimeout(500);
  };
  await showAt(50);
  const start = await hashCanvas(cell);
  await takeScreenshot("animated_curve_start");
  await showAt(400);
  assert.notEqual(await hashCanvas(cell), start);
  await takeScreenshot("animated_curve_later");
  await cell.getByRole("button", { name: "Remove this cell" }).click();
});

test("draws a fractal", async () => {
  await runSource("unknown z, c");
  const cell = await runSource("fractal(z^2 + c)");
  await page.waitForTimeout(800);
  await cell.scrollIntoViewIfNeeded();
  assert.equal(await cell.locator(".plot-message:not([hidden])").count(), 0);
  assert.ok(await countColors(cell) > 500);
  await takeScreenshot("fractal");
});

test("draws a circuit and measures, in the wasm engine", async () => {
  const cell = await runSource("circuit(2, [H, 1], [CNOT, 1, 2])");
  await cell.locator(".circuit-diagram").waitFor();
  const chances = await cell.locator(".state-column").evaluateAll((columns) => columns.map((column) => Number((column as HTMLElement).dataset.chance)));
  assert.deepEqual(chances, [0.5, 0, 0, 0.5]);
  const counts = await runSource("measure(ket(\"1\"), 5)");
  assert.match((await counts.locator(".katex-mathml").textContent()) ?? "", /5/);
});

test("draws a schematic, with netlistsvg loaded from its own file", async () => {
  const cell = await runSource('scope(schematic(voltage_source("in", 0, square(5, 100)), resistor("in", "out", 1e3), capacitor("out", 0, 1e-6), probe("out")))');
  await cell.locator(".schematic svg").waitFor();
  assert.equal(await cell.locator(".schematic-parts").count(), 0);
  await takeScreenshot("schematic");
});

test("stops a long program and says that the variables were reset", async () => {
  await newInput().fill("while true\nend");
  await newInput().press("Enter");
  await page.getByRole("button", { name: "Stop" }).click();
  await page.waitForFunction(() => [...document.querySelectorAll(".error")].some((error) => error.textContent.startsWith("stopped")));
  await page.waitForFunction(() => /variables were reset/.test(document.body.textContent ?? ""));
  await takeScreenshot("stopped");
  const after = await runSource("1/2 + 1/3");
  assert.equal(await after.locator(".katex").count(), 1);
});

test("shares a link to this same page", async () => {
  await page.context().grantPermissions(["clipboard-read", "clipboard-write"]);
  await page.getByRole("button", { name: "Copy a link that holds this notebook" }).click();
  await page.getByText("Link copied").waitFor();
  const link = await page.evaluate(() => navigator.clipboard.readText());
  assert.ok(link.startsWith(`${page.url()}#sheet=`), link);
  const visitor = await (await browser!.newContext()).newPage();
  await visitor.goto(link);
  await visitor.locator(".cell .katex").first().waitFor({ state: "attached" });
  assert.equal(await visitor.locator(".cell").count(), await cells().count());
  await visitor.context().close();
});

test("opens the Show HN sheet at its short address, with no error", async () => {
  const expected = readSheetCells(fileURLToPath(new URL("../../sheets/hn.math", import.meta.url)));
  const visitor = await (await browser!.newContext()).newPage();
  visitor.on("pageerror", (error) => problems.push(String(error)));
  visitor.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  await visitor.goto(new URL("hn/", page.url()).href);
  await visitor.getByText("life · B3/S23").waitFor();
  await visitor.waitForFunction(() => document.querySelectorAll(".schematic svg").length === 2);
  const sources = await visitor.locator(".cell textarea").evaluateAll((inputs) => inputs.map((input) => (input as HTMLTextAreaElement).value));
  assert.deepEqual(sources, expected);
  assert.equal(await visitor.locator(".cell .error").count(), 0);
  assert.equal(new URL(visitor.url()).pathname, SUB_PATH);
  await visitor.context().close();
});

test("loads only relative URLs and has no errors", () => {
  assert.ok(requestedUrls.every((path) => path.startsWith(SUB_PATH)), requestedUrls.join(", "));
  assert.ok(requestedUrls.some((path) => path.endsWith(".wasm")));
  // Ignore the favicon request of Chrome and failed API calls would show up as errors here.
  assert.deepEqual(problems, []);
});
