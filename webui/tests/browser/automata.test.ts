// Automata, life and bitplot in Chrome, against a real lunarsolve --web.
// SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

const program = fileURLToPath(new URL("../../../target/release/lunarsolve", import.meta.url));
let server: ChildProcess | undefined;
let browser: Browser | undefined;
let page: Page;
const problems: string[] = [];

before(async () => {
  const started = spawn(program, ["--web", "--port", "0"], { stdio: ["ignore", "pipe", "inherit"] });
  server = started;
  const url = await new Promise<string>((resolve, reject) => {
    started.once("exit", () => reject(new Error("the server ended")));
    started.stdout.on("data", (text: Buffer) => {
      const found = /http:\S+/.exec(String(text));
      if (found) resolve(found[0]);
    });
  });
  browser = await chromium.launch({ channel: "chromium-headless-shell", args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  page = await browser.newPage({ viewport: { width: 1000, height: 900 } });
  page.on("dialog", (dialog) => void dialog.accept());
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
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

/** The pixels of a WebGL canvas, as a text that changes when the picture does. */
const readCanvasPicture = (canvas: Locator) => canvas.evaluate((element: HTMLCanvasElement) => element.toDataURL());

const countCanvasColors = (canvas: Locator) => canvas.evaluate((element: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = element.width;
  copy.height = element.height;
  const context = copy.getContext("2d")!;
  context.drawImage(element, 0, 0);
  return new Set(new Uint32Array(context.getImageData(0, 0, copy.width, copy.height).data.buffer)).size;
});

const readData = (canvas: Locator, name: string) => canvas.evaluate((element, key) => (element as HTMLElement).dataset[key], name);

test("shows whole-number division and exact bits", async () => {
  const cell = await runSource("[7 // 2, -7 // 2, xor(12, 10), bitand(12, 10), bitor(12, 10)]");
  assert.match((await cell.locator(".katex-mathml").textContent()) ?? "", /\[3,\s+−4,\s+6,\s+8,\s+14\]/);
});

test("draws an elementary automaton as an image", async () => {
  const cell = await runSource("automaton(30)");
  const canvas = cell.locator("canvas.output-image");
  assert.deepEqual(await canvas.evaluate((element: HTMLCanvasElement) => [element.width, element.height]), [201, 100]);
  // The first row has a single live cell in the middle.
  const firstRow = await canvas.evaluate((element: HTMLCanvasElement) => {
    const { data } = element.getContext("2d")!.getImageData(0, 0, element.width, 1);
    return Array.from({ length: element.width }, (_, column) => (data[column * 4] ?? 0) > 0);
  });
  assert.equal(firstRow.filter(Boolean).length, 1);
  assert.ok(firstRow[100]);
  await cell.scrollIntoViewIfNeeded();
  await takeScreenshot("automaton_30");
  assert.match(await (await runSource("automaton(110, 51, 20)")).locator(".media-caption").textContent() ?? "", /51×20/);
});

test("runs the Game of Life on the graphics card, and pauses it", async () => {
  // A row of three cells flips between a row and a column.
  const cell = await runSource("life([[1, 1, 1]])");
  const canvas = cell.locator("canvas.life-canvas");
  await cell.scrollIntoViewIfNeeded();
  await page.waitForTimeout(400);
  assert.equal(await cell.locator(".automata-message").count(), 0);
  const play = cell.getByRole("button", { name: /^(Pause|Play)$/ });
  assert.equal(await play.getAttribute("title"), "Pause", "it plays by itself");
  const first = Number(await readData(canvas, "generation"));
  await page.waitForTimeout(600);
  assert.ok(Number(await readData(canvas, "generation")) > first, "the generations go by");
  await play.click();
  await cell.getByRole("button", { name: "Start again" }).click();
  assert.equal(await readData(canvas, "generation"), "0");
  const start = await readCanvasPicture(canvas);
  assert.equal(await readData(canvas, "alive"), "3");
  const step = cell.getByRole("button", { name: "Next generation" });
  await step.click();
  assert.equal(await readData(canvas, "generation"), "1");
  assert.equal(await readData(canvas, "alive"), "3");
  const flipped = await readCanvasPicture(canvas);
  assert.notEqual(flipped, start, "the row became a column");
  await step.click();
  assert.equal(await readCanvasPicture(canvas), start, "a blinker has period 2");
  await takeScreenshot("life_blinker");

  // A glider keeps its 5 cells while it walks.
  const glider = await runSource("life(\"glider\")");
  const gliderCanvas = glider.locator("canvas.life-canvas");
  await glider.getByRole("button", { name: /^(Pause|Play)$/ }).click();
  await glider.getByRole("button", { name: "Start again" }).click();
  const gliderStart = await readCanvasPicture(gliderCanvas);
  assert.equal(await readData(gliderCanvas, "alive"), "5");
  for (let generation = 0; generation < 8; generation++) await glider.getByRole("button", { name: "Next generation" }).click();
  assert.equal(await readData(gliderCanvas, "alive"), "5");
  assert.notEqual(await readCanvasPicture(gliderCanvas), gliderStart);
  await glider.scrollIntoViewIfNeeded();
  await takeScreenshot("life_glider");

  const soup = await runSource("life(\"random\", \"B36/S23\")");
  await soup.scrollIntoViewIfNeeded();
  await page.waitForTimeout(700);
  assert.ok(await countCanvasColors(soup.locator("canvas.life-canvas")) >= 3);
  await takeScreenshot("life_random");
  assert.match(await (await runSource("life(\"nonsense\")")).locator(".error").textContent() ?? "", /glider/);
});

test("draws a bit plot, which moves and zooms", async () => {
  const cell = await runSource("bitplot(mod(xor(i, j), j // i) < 1)");
  const canvas = cell.locator("canvas.bitplot-canvas");
  await cell.scrollIntoViewIfNeeded();
  await page.waitForTimeout(400);
  assert.equal(await cell.locator(".automata-message").count(), 0);
  assert.ok(await countCanvasColors(canvas) >= 2, "the plot has two colors");
  assert.equal(await cell.getByRole("button", { name: /^(Pause|Play)$/ }).count(), 0, "a formula without t does not move");
  await takeScreenshot("bitplot_multitexture");

  const before = await readCanvasPicture(canvas);
  const [firstI] = JSON.parse((await readData(canvas, "view")) ?? "[]") as number[];
  const box = (await canvas.boundingBox())!;
  await page.mouse.move(box.x + 200, box.y + 200);
  await page.mouse.down();
  await page.mouse.move(box.x + 120, box.y + 150, { steps: 4 });
  await page.mouse.up();
  await page.waitForTimeout(150);
  const [movedI] = JSON.parse((await readData(canvas, "view")) ?? "[]") as number[];
  assert.ok(movedI! > firstI!, "dragging left shows cells further right");
  const afterDrag = await readCanvasPicture(canvas);
  assert.notEqual(afterDrag, before);

  const [, , sizeBefore] = JSON.parse((await readData(canvas, "view")) ?? "[]") as number[];
  await page.keyboard.down("Control");
  await page.mouse.wheel(0, -200);
  await page.keyboard.up("Control");
  await page.waitForTimeout(150);
  const [, , sizeAfter] = JSON.parse((await readData(canvas, "view")) ?? "[]") as number[];
  assert.ok(sizeAfter! < sizeBefore!, "Ctrl + wheel zooms in");
  await cell.getByRole("button", { name: "Show the first view again" }).click();
  await page.waitForTimeout(150);
  assert.equal(await readCanvasPicture(canvas), before, "reset shows the first view");
});

test("animates a bit plot with t, and shows errors", async () => {
  const cell = await runSource("bitplot(xor(i, j) < mod(t, 256))");
  const canvas = cell.locator("canvas.bitplot-canvas");
  await cell.scrollIntoViewIfNeeded();
  await page.waitForTimeout(300);
  const first = await readData(canvas, "time");
  const picture = await readCanvasPicture(canvas);
  await page.waitForTimeout(600);
  assert.notEqual(await readData(canvas, "time"), first, "t runs");
  assert.notEqual(await readCanvasPicture(canvas), picture, "the picture changes with t");
  await cell.getByRole("button", { name: "Pause" }).click();
  const paused = await readData(canvas, "time");
  await page.waitForTimeout(300);
  assert.equal(await readData(canvas, "time"), paused);
  await takeScreenshot("bitplot_time");

  const moved = await runSource("bitplot(xor(i, j) * i < 1 + mod(t, 10000), -500, 0, 640)");
  assert.deepEqual(JSON.parse((await readData(moved.locator("canvas.bitplot-canvas"), "view")) ?? "[]").slice(0, 2), [-500, 0]);
  assert.match(await (await runSource("bitplot(x < 1)")).locator(".error").textContent() ?? "", /only knows i, j and t/);
  assert.match(await (await runSource("bitplot(i / j)")).locator(".error").textContent() ?? "", /\/\//);
});

test("removing a cell stops its graphics", async () => {
  await page.getByRole("button", { name: "Remove every cell and forget everything" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
});

test("the page logs no errors", () => assert.deepEqual(problems, []));
