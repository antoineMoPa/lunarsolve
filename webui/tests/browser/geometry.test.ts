// Geometry pictures and points that move, in Chrome, against a real lunarsolve --web.
// SCREENSHOTS=folder keeps pictures. TIMINGS=1 prints how long the reruns of a drag take.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

import { SAMPLES } from "../../src/samples/sample_list.ts";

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
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.on("dialog", (dialog) => void dialog.accept());
  await page.goto(url);
});

after(async () => {
  await browser?.close();
  server?.kill();
});

beforeEach(async () => {
  await page.mouse.up();
  await page.getByRole("button", { name: "Remove every cell" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
});

const newInput = () => page.locator(".new-input textarea");
const cells = () => page.locator(".cell");
const readSource = (cell: Locator) => cell.locator("textarea").inputValue();

async function runSource(source: string): Promise<Locator> {
  const count = await cells().count();
  await newInput().fill(source);
  await newInput().press("Enter");
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected, count + 1, { timeout: 60_000 });
  return cells().nth(count);
}

/** Two frames: one for the drawing that waits, one to see it. */
const waitForDrawing = () => page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))));

async function takeScreenshot(name: string): Promise<void> {
  await waitForDrawing();
  if (process.env.SCREENSHOTS) await page.screenshot({ path: join(process.env.SCREENSHOTS, `${name}.png`) });
}

const readPixels = (cell: Locator) => cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => canvas.toDataURL());

async function waitForSource(cell: Locator, pattern: RegExp): Promise<void> {
  await page.waitForFunction(([element, text]) => new RegExp(text).test((element as HTMLElement).querySelector("textarea")!.value),
    [await cell.elementHandle(), pattern.source] as const);
}

async function findCenter(handle: Locator): Promise<{ x: number; y: number }> {
  const box = await handle.boundingBox();
  assert.ok(box);
  return { x: box.x + box.width / 2, y: box.y + box.height / 2 };
}

const TRIANGLE = "a = [0, 0]; b = [4, 0]; c = [1, 3]\no = circumcenter(a, b, c)";
const readLegend = (cell: Locator) => cell.locator(".geometry-legend .katex-mathml").allTextContents();

test("draws a picture with its legend", async () => {
  const cell = await runSource(`${TRIANGLE}\ndraw(polygon(a, b, c), circle(a, b, c), line(a, o), a, b, c, o)`);
  await waitForDrawing();
  assert.equal(await cell.locator(".geometry-legend .plot-item").count(), 3);
  const colors = await cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => {
    const { data } = canvas.getContext("2d")!.getImageData(0, 0, canvas.width, canvas.height);
    return [...new Set(new Uint32Array(data.buffer))].map((pixel) => (pixel & 0xffffff).toString(16).padStart(6, "0"));
  });
  // Blue, green and red bytes: the polygon, the circle, the line, movable points and computed points.
  for (const color of ["ed8c33", "2466e7", "88a800", "eee8e6", "058ed2"]) assert.ok(colors.includes(color), color);
  await takeScreenshot("geometry_triangle");
});

test("dragging a point changes its source and the picture, and keeps the zoom", async () => {
  const points = await runSource(TRIANGLE);
  const other = await runSource("1/3 + 1/6");
  const cell = await runSource("draw(polygon(a, b, c), circle(a, b, c), a, b, c, o)");
  await cell.scrollIntoViewIfNeeded();
  await cell.getByRole("button", { name: "Zoom out" }).click();
  await waitForDrawing();
  const handle = cell.locator('[data-point="a"]');
  const still = cell.locator('[data-point="b"]');
  const start = await findCenter(handle);
  const oldStill = await findCenter(still);
  const oldLegend = await readLegend(cell);
  const oldPixels = await readPixels(cell);
  await page.evaluate(() => {
    const marks = window as unknown as { kept: Element[] };
    marks.kept = [document.querySelector(".geometry-stage canvas")!, document.querySelectorAll(".cell")[1]!.querySelector(".formula")!];
  });

  await handle.hover();
  await takeScreenshot("geometry_hover");
  await page.mouse.down();
  await page.mouse.move(start.x - 40, start.y + 30, { steps: 8 });
  await waitForSource(points, /^a = \[-[\d.]+, -[\d.]+\]; b = \[4, 0\]; c = \[1, 3\]\n/);
  const during = await readSource(points);
  // Still the same drag, after at least one run.
  await page.mouse.move(start.x - 80, start.y + 60, { steps: 8 });
  await page.waitForFunction(([element, old]) => (element as HTMLTextAreaElement).value !== old, [await points.locator("textarea").elementHandle(), during] as const);
  await takeScreenshot("geometry_dragging");
  await page.mouse.up();
  await page.waitForFunction((old) => [...document.querySelectorAll(".geometry-legend .katex-mathml")].map((element) => element.textContent).join() !== old, oldLegend.join());
  await waitForDrawing();

  const end = await findCenter(handle);
  assert.ok(Math.hypot(end.x - start.x + 80, end.y - start.y - 60) < 6, JSON.stringify({ start, end }));
  const newStill = await findCenter(still);
  assert.ok(Math.hypot(newStill.x - oldStill.x, newStill.y - oldStill.y) < 1, "the zoom stays");
  assert.notEqual(await readPixels(cell), oldPixels);
  assert.equal(await page.evaluate(() => (window as unknown as { kept: Element[] }).kept.every((element) => element.isConnected)), true);
  assert.match((await other.locator(".katex-mathml").textContent()) ?? "", /1.*2/);
  // The saved notebook holds the new numbers too.
  const source = await readSource(points);
  assert.ok((await page.evaluate(() => JSON.stringify({ ...localStorage }))).includes(source.split(";")[0]!));
});

test("a point made by a formula does not move: the view does", async () => {
  const cell = await runSource(`${TRIANGLE}\ndraw(polygon(a, b, c), a, b, c, o)`);
  await cell.scrollIntoViewIfNeeded();
  await waitForDrawing();
  assert.deepEqual(await cell.locator(".geometry-handle").evaluateAll((handles) => handles.map((handle) => (handle as HTMLElement).dataset.point)), ["a", "b", "c"]);
  // o is [2, 1], between a at [0, 0] and b at [4, 0].
  const a = await findCenter(cell.locator('[data-point="a"]'));
  const b = await findCenter(cell.locator('[data-point="b"]'));
  const o = { x: (a.x + b.x) / 2, y: a.y - (b.x - a.x) / 4 };
  const source = await readSource(cell);
  await page.mouse.move(o.x, o.y);
  await page.mouse.down();
  await page.mouse.move(o.x + 50, o.y + 20, { steps: 4 });
  await page.mouse.up();
  await waitForDrawing();
  assert.equal(await readSource(cell), source);
  const moved = await findCenter(cell.locator('[data-point="a"]'));
  assert.ok(Math.hypot(moved.x - a.x - 50, moved.y - a.y - 20) < 1);
});

test("arrow keys move the focused point, and a click does not", async () => {
  const cell = await runSource("a = [1/3, 1/2]; b = [2, 2]\ndraw(segment(a, b), a, b)");
  await waitForDrawing();
  const handle = cell.locator('[data-point="a"]');
  await handle.click();
  await waitForDrawing();
  assert.match(await readSource(cell), /^a = \[1\/3, 1\/2\];/);
  await handle.focus();
  await page.keyboard.press("ArrowUp");
  await waitForSource(cell, /^a = \[1\/3, 0\.5\d+\];/);
  await page.keyboard.press("ArrowRight");
  await page.keyboard.press("ArrowRight");
  await waitForSource(cell, /^a = \[0\.3\d+, 0\.5\d+\];/);
  assert.ok(await handle.evaluate((element) => element === document.activeElement), "the point keeps the focus");
  await takeScreenshot("geometry_focus");
});

test("an error during a drag keeps the picture, so that the point can come back", async () => {
  const cell = await runSource(`${TRIANGLE}\ndraw(circle(a, b, c), a, b, c, o)`);
  await cell.scrollIntoViewIfNeeded();
  await waitForDrawing();
  const c = await findCenter(cell.locator('[data-point="c"]'));
  const a = await findCenter(cell.locator('[data-point="a"]'));
  await page.mouse.move(c.x, c.y);
  await page.mouse.down();
  // On the line from a to b there is no circle.
  await page.mouse.move(c.x, a.y, { steps: 6 });
  await cell.locator(".error").waitFor();
  assert.match(await readSource(cell), /c = \[1, 0\]/);
  assert.equal(await cell.locator(".geometry-stage.outdated").count(), 1);
  await takeScreenshot("geometry_error");
  await page.mouse.move(c.x, a.y - 60, { steps: 6 });
  await cell.locator(".error").waitFor({ state: "detached" });
  await page.mouse.up();
  await waitForDrawing();
  assert.equal(await cell.locator(".geometry-stage.outdated").count(), 0);
  assert.equal(await cells().count(), 1);
});

test("measures the reruns of a drag", { skip: !process.env.TIMINGS }, async () => {
  await runSource("unknown x");
  const points = await runSource(TRIANGLE);
  const cell = await runSource("draw(polygon(a, b, c), circle(a, b, c), a, b, c, o)");
  await waitForDrawing();
  await cell.scrollIntoViewIfNeeded();
  const { x, y } = await findCenter(cell.locator('[data-point="a"]'));
  await points.locator("textarea").evaluate((box: HTMLTextAreaElement) => {
    const times: number[] = [];
    Object.assign(window, { dragTimes: times });
    let last = box.value;
    const watch = () => {
      if (box.value !== last) times.push(performance.now());
      last = box.value;
      setTimeout(watch, 0);
    };
    watch();
  });
  await page.mouse.move(x, y);
  await page.mouse.down();
  for (let step = 1; step <= 200; step += 1) await page.mouse.move(x - step, y + step / 2);
  await page.mouse.up();
  const times = await page.evaluate(() => (window as unknown as { dragTimes: number[] }).dragTimes);
  const gaps = times.slice(1).map((time, index) => time - times[index]!).sort((left, right) => left - right);
  console.log(`${gaps.length} reruns, median ${gaps[gaps.length >> 1]?.toFixed(1)} ms, slowest ${gaps.at(-1)?.toFixed(1)} ms`);
});

test("every geometry sample runs alone", async () => {
  const samples = SAMPLES.filter((sample) => sample.group === "Geometry");
  assert.ok(samples.length >= 5);
  const failures: string[] = [];
  for (const { title, source } of samples) {
    await page.getByRole("button", { name: "Remove every cell" }).click();
    await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
    const cell = await runSource(source);
    failures.push(...(await cell.locator(".error").allTextContents()).map((message) => `${title}: ${message}`));
    await cell.scrollIntoViewIfNeeded();
    await takeScreenshot(`geometry_sample_${title.replaceAll(/\W+/g, "_")}`);
  }
  assert.deepEqual(failures, []);
});

test("points and segments of space draw in the 3D box, with their names", async () => {
  const cell = await runSource("a = [0, 0, 0]\nb = [1, 2, 3]\ndraw(segment(a, b), a, b)");
  await cell.locator("canvas.plot-canvas").waitFor();
  assert.deepEqual(await cell.locator(".error").allTextContents(), []);
  assert.match(await cell.locator(".plot-legend").innerText(), /segment/);
  await takeScreenshot("geometry_space_segment");
});

test("dragging a named point of space rewrites its 3 numbers and runs again", async () => {
  const cell = await runSource("a = [0, 0, 0]\nb = [1, 2, 3]\ndraw(segment(a, b), b)");
  const canvas = cell.locator("canvas.plot-canvas");
  await canvas.waitFor();
  await canvas.scrollIntoViewIfNeeded();
  const box = (await canvas.boundingBox())!;
  // The grab cursor shows where b is.
  let grab: { x: number; y: number } | null = null;
  for (let y = box.y + 4; y < box.y + box.height && !grab; y += 8) {
    for (let x = box.x + 4; x < box.x + box.width; x += 8) {
      await page.mouse.move(x, y);
      if (await canvas.evaluate((element) => (element as HTMLElement).style.cursor === "grab")) {
        grab = { x, y };
        break;
      }
    }
  }
  assert.ok(grab, "b shows a grab cursor");
  await page.mouse.down();
  await page.mouse.move(grab.x - 40, grab.y + 30, { steps: 5 });
  await page.mouse.up();
  await page.waitForFunction(() => !(document.querySelector(".cell textarea") as HTMLTextAreaElement).value.includes("b = [1, 2, 3]"));
  assert.match(await readSource(cell), /b = \[-?[\d.]+, -?[\d.]+, -?[\d.]+\]/);
  assert.deepEqual(await cell.locator(".error").allTextContents(), []);
});

test("the page reported no error", () => {
  assert.deepEqual(problems, []);
});
