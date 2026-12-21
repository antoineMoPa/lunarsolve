// Quantum pictures in Chrome, against a real lunarsolve --web.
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

/** The pixels of a canvas, as a text that changes when the picture does. */
const readCanvasPicture = (canvas: Locator) => canvas.evaluate((element: HTMLCanvasElement) => element.toDataURL());

/** The chance of each basis state, as the bars show it. */
const readBarHeights = (cell: Locator) => cell.locator(".state-column").evaluateAll((columns) => columns.map((column) => Number((column as HTMLElement).dataset.chance)));

test("draws a Bell circuit, its bars and two short Bloch arrows", async () => {
  const cell = await runSource("circuit(2, [H, 1], [CNOT, 1, 2])");
  assert.equal(await cell.locator(".error").count(), 0);
  assert.equal(await cell.locator(".circuit-control").count(), 1, "CNOT has one control dot");
  assert.equal(await cell.locator(".circuit-target").count(), 1, "and one target");
  assert.deepEqual(await readBarHeights(cell), [0.5, 0, 0, 0.5]);
  assert.match((await cell.locator(".bloch-caption").first().textContent()) ?? "", /length 0\.00/);
  await cell.scrollIntoViewIfNeeded();
  await takeScreenshot("quantum_bell");
  // The column after H: qubit 1 is |+>, nothing is entangled yet.
  await cell.getByRole("button", { name: "Show the state after step 1" }).click();
  assert.deepEqual(await readBarHeights(cell), [0.5, 0, 0.5, 0]);
  assert.doesNotMatch((await cell.locator(".bloch-caption").first().textContent()) ?? "", /length/);
  await cell.getByRole("button", { name: "Show the start state" }).click();
  assert.deepEqual(await readBarHeights(cell), [1, 0, 0, 0]);
});

test("animates a Bloch sphere with t", async () => {
  const cell = await runSource("unknown t\nbloch(Ry(t) * ket(\"0\"))");
  const canvas = cell.locator("canvas.bloch-canvas");
  await cell.scrollIntoViewIfNeeded();
  const first = await readCanvasPicture(canvas);
  await page.waitForTimeout(500);
  assert.notEqual(await readCanvasPicture(canvas), first, "the arrow turns");
  await takeScreenshot("quantum_rabi");
});

test("colors bars by phase, and runs Grover's search", async () => {
  const rainbow = await runSource("show_state(qft(3) * ket(\"001\"))");
  const colors = await rainbow.locator(".state-bar").evaluateAll((bars) => bars.map((bar) => (bar as HTMLElement).style.background));
  assert.equal(new Set(colors).size, 8, "8 phases, 8 colors");
  await rainbow.scrollIntoViewIfNeeded();
  await takeScreenshot("quantum_qft");
  const grover = await runSource("o = oracle(\"101\")\nd = diffusion(3)\ncircuit(3, [H, 1], [H, 2], [H, 3], [\"Oracle\", o, 1, 2, 3], [\"Diffuse\", d, 1, 2, 3], [\"Oracle\", o, 1, 2, 3], [\"Diffuse\", d, 1, 2, 3])");
  const heights = await readBarHeights(grover);
  assert.ok((heights[5] ?? 0) > 0.9, "|101> comes out most of the time");
  await grover.scrollIntoViewIfNeeded();
  await takeScreenshot("quantum_grover");
  assert.deepEqual(problems, []);
});
