// Uses the page in Chrome, against a real lunarsolve --web.
// SCREENSHOTS=folder keeps pictures of the plots.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

// npm run test:browser builds it first.
const program = fileURLToPath(new URL("../../../vm/target/release/lunarsolve", import.meta.url));
let server: ChildProcess | undefined;
let browser: Browser | undefined;
let page: Page;
let url: string;
const problems: string[] = [];

before(async () => {
  const started = spawn(program, ["--web"], { stdio: ["ignore", "pipe", "inherit"] });
  server = started;
  url = await new Promise<string>((resolve, reject) => {
    started.once("exit", () => reject(new Error("the server ended")));
    started.stdout.on("data", (text: Buffer) => {
      const found = /http:\S+/.exec(String(text));
      if (found) resolve(found[0]);
    });
  });
  browser = await chromium.launch({ channel: "chrome", args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  page = await browser.newPage({ viewport: { width: 1000, height: 900 } });
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.on("dialog", (dialog) => void dialog.accept());
  await page.goto(url);
});

after(async () => {
  await browser?.close();
  server?.kill();
});

const newInput = () => page.locator(".new-input textarea");
const cells = () => page.locator(".cell");

async function runSource(source: string): Promise<Locator> {
  const count = await cells().count();
  await newInput().fill(source);
  await newInput().press("Enter");
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected, count + 1);
  return cells().nth(count);
}

async function takeScreenshot(name: string): Promise<void> {
  await page.waitForTimeout(250);
  if (process.env.SCREENSHOTS) await page.screenshot({ path: join(process.env.SCREENSHOTS, `${name}.png`) });
}

/** How many different colors a plot has: an empty one has few. */
const countCanvasColors = (cell: Locator) => cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => {
  const { data } = canvas.getContext("2d")!.getImageData(0, 0, canvas.width, canvas.height);
  return new Set(new Uint32Array(data.buffer)).size;
});

test("shows formulas with KaTeX", async () => {
  assert.ok(await page.locator(".input-hint").isVisible());
  await takeScreenshot("empty");
  await runSource("unknown x, y, z");
  const cell = await runSource("integrate(x*exp(x)) / 2");
  assert.equal(await cell.locator(".katex").count(), 1);
  const lines = await runSource("print(1/3)\nprint(\"a_b\")\nsqrt(x^2 + 1)/(2*y_1)".replace("y_1", "y"));
  assert.equal(await lines.locator(".katex").count(), 2);
  assert.equal(await lines.locator(".output-text").textContent(), "a_b");
  assert.ok(!(await page.locator(".input-hint").isVisible()));
  await takeScreenshot("formulas");
});

test("adds a line inside an unfinished block", async () => {
  await newInput().fill("function double(n)");
  await newInput().press("Enter");
  await page.waitForFunction(() => document.querySelector<HTMLTextAreaElement>(".new-input textarea")?.value.endsWith("\n"));
  await newInput().pressSequentially("return 2n");
  await newInput().press("Shift+Enter");
  await newInput().pressSequentially("end");
  await newInput().press("Enter");
  await page.waitForFunction(() => document.querySelector<HTMLTextAreaElement>(".new-input textarea")?.value === "");
  const cell = await runSource("double(21)");
  assert.match((await cell.locator(".katex-mathml").textContent()) ?? "", /42/);
});

test("draws and moves curves", async () => {
  const cell = await runSource("plot([sin(x), 1/x, x/3])");
  await takeScreenshot("curves");
  assert.ok((await countCanvasColors(cell)) > 20);
  const canvas = cell.locator("canvas");
  await canvas.scrollIntoViewIfNeeded();
  const box = await canvas.boundingBox();
  assert.ok(box);
  await page.mouse.move(box.x + box.width * 0.75, box.y + 100);
  await page.waitForSelector(".plot-tooltip:not([hidden])");
  const readings = await cell.locator(".plot-tooltip-row").allTextContents();
  assert.equal(readings.length, 4);
  assert.match(readings[0] ?? "", /^5(\.0\d*)?x$|^4\.9\d*x$/);
  await takeScreenshot("curves_tooltip");
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.25, box.y + 140, { steps: 5 });
  await page.mouse.up();
  await page.waitForTimeout(200);
  assert.match((await cell.locator(".plot-tooltip-row").allTextContents())[0] ?? "", /^5(\.0\d*)?x$|^4\.9\d*x$/);
  await takeScreenshot("curves_moved");
});

test("draws equations", async () => {
  const cell = await runSource("plot([x^2 + y^2 == 4, y == x^3 - x])");
  await takeScreenshot("equations");
  assert.ok((await countCanvasColors(cell)) > 20);
});

test("draws surfaces", async () => {
  const surfaces: [name: string, source: string][] = [
    ["sphere", "plot(x^2 + y^2 + z^2 == 4)"],
    ["heights", "plot(sin(x)*cos(y))"],
    ["heart", "plot((x^2 + 9/4*y^2 + z^2 - 1)^3 == x^2*z^3 + 9/80*y^2*z^3)"],
    ["steep_heights", "plot(1/(x*y))"],
    ["two_surfaces", "plot([x^2 + y^2 - z^2 == 1, z == x/2], -3, 3)"],
  ];
  for (const [name, source] of surfaces) {
    const cell = await runSource(source);
    await page.waitForTimeout(400);
    await cell.scrollIntoViewIfNeeded();
    await takeScreenshot(name);
    assert.equal(await cell.locator(".plot-message:not([hidden])").count(), 0);
    assert.ok((await countCanvasColors(cell)) > 200, name);
  }
});

/** Copies a WebGL canvas into a 2D one to count its colors, and tells the share of dark pixels. */
const readGpuCanvas = (cell: Locator) => cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = canvas.width;
  copy.height = canvas.height;
  const context = copy.getContext("2d")!;
  context.drawImage(canvas, 0, 0);
  const { data } = context.getImageData(0, 0, copy.width, copy.height);
  const pixels = new Uint32Array(data.buffer);
  const dark = pixels.filter((pixel) => (pixel & 0xff) + ((pixel >> 8) & 0xff) + ((pixel >> 16) & 0xff) < 60).length;
  return { colors: new Set(pixels).size, darkShare: dark / pixels.length };
});

test("draws complex plots on the graphics card", async () => {
  await runSource("unknown z, c");
  const domain = await runSource("plot_complex((z^2 - 1)/(z^2 + z + 1), -3, 3)");
  await page.waitForTimeout(500);
  await domain.scrollIntoViewIfNeeded();
  await takeScreenshot("domain_coloring");
  assert.equal(await domain.locator(".plot-message:not([hidden])").count(), 0);
  assert.ok((await readGpuCanvas(domain)).colors > 1000);

  const mandelbrot = await runSource("fractal(z^2 + c)");
  await page.waitForTimeout(500);
  await mandelbrot.scrollIntoViewIfNeeded();
  await takeScreenshot("mandelbrot");
  assert.equal(await mandelbrot.locator(".plot-message:not([hidden])").count(), 0);
  const before = await readGpuCanvas(mandelbrot);
  assert.ok(before.colors > 500);
  // The inside of the set is dark.
  assert.ok(before.darkShare > 0.05 && before.darkShare < 0.6, String(before.darkShare));

  const canvas = mandelbrot.locator("canvas");
  const box = await canvas.boundingBox();
  assert.ok(box);
  await page.mouse.move(box.x + box.width * 0.5, box.y + 190);
  assert.match((await mandelbrot.locator(".plot-tooltip").textContent()) ?? "", /^-?\d+\.\d+ [+−] \d+\.\d+i$/);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.5 + 120, box.y + 190, { steps: 4 });
  await page.mouse.up();
  await mandelbrot.getByRole("button", { name: "Zoom in (or Ctrl + wheel)" }).click();
  await mandelbrot.getByRole("button", { name: "Zoom in (or Ctrl + wheel)" }).click();
  await page.waitForTimeout(300);
  await takeScreenshot("mandelbrot_moved");
  const after = await readGpuCanvas(mandelbrot);
  assert.notEqual(after.darkShare, before.darkShare);

  const julia = await runSource("fractal(z^2 + (-4/5 + 39/250*i), 300)");
  await page.waitForTimeout(500);
  await julia.scrollIntoViewIfNeeded();
  await takeScreenshot("julia");
  assert.ok((await readGpuCanvas(julia)).colors > 500);

  const refused = await runSource("unknown g(z)\nplot_complex(g(z))");
  assert.match((await refused.locator(".error").textContent()) ?? "", /cannot draw g/);
  await refused.getByRole("button", { name: "Remove this cell" }).click();
});

test("offers to define a missing name", async () => {
  const cell = await runSource("t^2 + t^2");
  await takeScreenshot("missing_name");
  await cell.getByRole("button", { name: "Calculate with t as an unknown" }).click();
  await cell.locator(".katex").waitFor();
  assert.equal(await cell.locator(".error").count(), 0);
});

test("stops a long program", async () => {
  await newInput().fill("while true\nend");
  await newInput().press("Enter");
  await page.getByRole("button", { name: "Stop" }).click();
  await page.waitForFunction(() => [...document.querySelectorAll(".error")].some((error) => error.textContent.startsWith("stopped")));
  const after = await runSource("1/2 + 1/3");
  assert.equal(await after.locator(".katex").count(), 1);
  await cells().filter({ has: page.locator(".error") }).getByRole("button", { name: "Remove this cell" }).click();
});

test("runs everything again when a cell changes", async () => {
  await page.getByRole("button", { name: "Start an empty notebook" }).click();
  await runSource("a = 2");
  const cell = await runSource("a * 10");
  const first = cells().first().locator("textarea");
  await first.fill("a = 5");
  await first.press("Enter");
  await cell.locator(".katex-mathml", { hasText: "50" }).waitFor({ state: "attached" });
  await newInput().focus();
  await newInput().press("ArrowUp");
  assert.equal(await newInput().inputValue(), "a * 10");
  await newInput().fill("");
});

test("keeps the notebook after a reload, and opens files", async () => {
  await page.reload();
  await page.locator(".katex-mathml", { hasText: "50" }).waitFor({ state: "attached" });
  const file = join(mkdtempSync(join(tmpdir(), "lunarsolve-")), "play.math");
  writeFileSync(file, "# a file\nunknown x\n\nfunction f(n)\n  a = n\n\n  return a^2\nend\n\nf(x + 1)\n");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a .math file" }).click();
  await (await chooser).setFiles(file);
  await page.locator(".katex-mathml", { hasText: "(x+1)" }).waitFor({ state: "attached" });
  assert.equal(await page.locator(".error").count(), 0, await page.locator(".error").allTextContents().then(String));
});

test("refuses other web sites", async () => {
  const post = (headers: Record<string, string>) => fetch(`${url}/api/open`, { method: "POST", headers, body: "{}" });
  assert.equal((await post({ "content-type": "text/plain" })).status, 400);
  assert.equal((await post({ "content-type": "application/json" })).status, 200);
});

test("the page logs no errors", () => assert.deepEqual(problems, []));
