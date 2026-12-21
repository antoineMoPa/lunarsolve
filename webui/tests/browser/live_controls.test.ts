// Sliders, walls drawn on a map, and ans, in Chrome against a real lunarsolve --web.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

import { STRUCTURE_SAMPLES } from "../../src/samples/math_samples.ts";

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
  page = await browser.newPage({ viewport: { width: 1000, height: 1600 } });
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.on("dialog", (dialog) => void dialog.accept());
  await page.goto(url);
});

after(async () => {
  await browser?.close();
  server?.kill();
});

async function runOnlyCell(source: string) {
  await page.getByRole("button", { name: "Remove every cell" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
  await page.locator(".new-input textarea").fill(source);
  await page.locator(".new-input textarea").press("Enter");
  const cell = page.locator(".cell").first();
  await cell.waitFor();
  return cell;
}

async function takePicture(name: string) {
  const folder = process.env["SCREENSHOTS"];
  if (folder) await page.locator(".cell").first().screenshot({ path: join(folder, `${name}.png`) });
}

test("a slider rewrites its number, reruns the notebook, and keeps the plot in place", async () => {
  const cell = await runOnlyCell("k = slider(2, 0, 10)\nunknown x\nplot(k*x, 0, 1)\n100*k");
  await cell.locator(".katex", { hasText: "200" }).first().waitFor();
  const canvas = await cell.locator("canvas").elementHandle();
  const slider = cell.locator(".slider-row input");
  const box = (await slider.boundingBox())!;
  await page.mouse.move(box.x + box.width * 0.2, box.y + box.height / 2);
  await page.mouse.down();
  for (const share of [0.3, 0.5, 0.6, 0.7, 0.8]) await page.mouse.move(box.x + box.width * share, box.y + box.height / 2, { steps: 4 });
  await page.mouse.up();
  const value = Number(await slider.inputValue());
  assert.ok(value > 7 && value < 9, `the slider is at ${value}`);
  await cell.locator(".output-text, .formula", { hasText: String(Math.round(100 * value)) }).first().waitFor();
  assert.match(await cell.locator("textarea").inputValue(), new RegExp(`^k = slider\\(${value}, 0, 10\\)`));
  assert.ok(await canvas!.evaluate((element) => element.isConnected), "the plot left the page");
  // The run in a new session, once the slider rests.
  await page.waitForTimeout(1200);
  assert.ok(await canvas!.evaluate((element) => element.isConnected));
  assert.equal(await cell.locator(".error, .plot-message:visible").count(), 0);
  await takePicture("slider");
});

test("draws walls on a map, and moves the goal", async () => {
  const cell = await runOnlyCell('explore(["S...", "....", "...G"], "a*", "dijkstra")');
  await cell.locator(".search-note").waitFor();
  const canvas = cell.locator("canvas").first();
  const box = (await canvas.boundingBox())!;
  const goTo = (row: number, column: number) => page.mouse.move(box.x + (column + 0.5) * box.width / 4, box.y + (row + 0.5) * box.height / 3, { steps: 5 });
  await goTo(0, 1);
  await page.mouse.down();
  await goTo(1, 1);
  await page.mouse.up();
  const source = cell.locator("textarea");
  await page.waitForFunction(() => document.querySelector<HTMLTextAreaElement>(".cell textarea")?.value.includes('"S#..", ".#..", "...G"'));
  await cell.locator(".search-title", { hasText: "cost 5" }).first().waitFor();
  await goTo(2, 3);
  await page.mouse.down();
  await goTo(0, 2);
  await page.mouse.up();
  await cell.locator(".search-title", { hasText: "cost 6" }).first().waitFor();
  assert.match(await source.inputValue(), /"S#G\.", "\.#\.\.", "\.\.\.\."/);
  await takePicture("walls");
});

test("drags the goal and a corner of a grid map, and the points in the cells follow", async () => {
  const cell = await runOnlyCell("corner = [4, 5]\nfield = grid_map(10, 6, [1, 3], [10, 3], wall([4, 1], corner), slow(circle([7, 3], 1.5), 5))\nexplore(field)");
  await cell.locator(".search-note", { hasText: "Drag S, G or a corner" }).waitFor();
  await cell.locator(".player input").press("End");
  const canvas = cell.locator("canvas").first();
  const box = (await canvas.boundingBox())!;
  const goTo = (x: number, y: number) => page.mouse.move(box.x + (x - 0.5) * box.width / 10, box.y + (6.5 - y) * box.height / 6, { steps: 6 });
  const drag = async (from: [number, number], to: [number, number]) => {
    await goTo(...from);
    await page.mouse.down();
    await goTo(...to);
    await page.mouse.up();
  };
  const waitForSource = (text: string) => page.waitForFunction((wanted) => document.querySelector<HTMLTextAreaElement>(".cell textarea")?.value.includes(wanted), text);
  await drag([10, 3], [9, 1]);
  await waitForSource("[1, 3], [9, 1]");
  await drag([4, 5], [4, 2]);
  await waitForSource("corner = [4, 2]");
  await drag([7, 3], [7, 5]);
  await waitForSource("circle([7, 5], 1.5)");
  await cell.locator(".search-title", { hasText: "cost 10" }).nth(1).waitFor();
  assert.equal(await cell.locator(".error").count(), 0);
  await takePicture("shapes");
});

test("the step slider of a search goes to its end", async () => {
  const sample = STRUCTURE_SAMPLES.find(({ title }) => title === "A* against Dijkstra")!;
  const cell = await runOnlyCell(sample.source);
  await cell.locator(".player input").press("End");
  await cell.locator(".search-title", { hasText: "cost" }).nth(1).waitFor();
  const explored = (await cell.locator(".search-title").allTextContents()).map((title) => /explored (\d+), cost (\d+)/.exec(title)!.slice(1).map(Number));
  assert.equal(explored[0]![1], explored[1]![1]);
  assert.ok(explored[0]![0]! < explored[1]![0]!, "A* explores fewer cells");
  await takePicture("search_done");
});

test("ans is the last result of the cell above", async () => {
  await runOnlyCell("6*7");
  await page.locator(".new-input textarea").fill("ans + 1");
  await page.locator(".new-input textarea").press("Enter");
  await page.locator(".cell").nth(1).locator(".katex", { hasText: "43" }).first().waitFor();
});

test("the page reported no error", () => {
  assert.deepEqual(problems, []);
});
