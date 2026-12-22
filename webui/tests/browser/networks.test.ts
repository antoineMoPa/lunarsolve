// A network trained in the sheet, and a robot arm that follows the mouse through it, in Chrome.
// SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

import { SAMPLES } from "../../src/samples/sample_list.ts";

const program = process.env.LUNARSOLVE ?? fileURLToPath(new URL("../../../target/release/lunarsolve", import.meta.url));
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
  page = await browser.newPage({ viewport: { width: 1000, height: 1100 } });
  page.setDefaultTimeout(15_000);
  page.on("pageerror", (error) => problems.push(String(error)));
  await page.goto(url);
});

after(async () => {
  await browser?.close();
  server?.kill();
});

const readSource = () => page.locator(".cell textarea").first().inputValue();

async function takeScreenshot(name: string): Promise<void> {
  if (process.env.SCREENSHOTS) await page.screenshot({ path: join(process.env.SCREENSHOTS, `${name}.png`) });
}

test("the arm follows a dragged target through a network trained in the sheet", async () => {
  const sample = SAMPLES.find(({ title }) => title === "A network that learns a robot arm");
  assert.ok(sample);
  const input = page.locator(".new-input textarea");
  await input.fill(sample.source);
  await input.press("Enter");
  const canvas = page.locator(".cell canvas").first();
  await canvas.waitFor({ timeout: 60_000 });
  await canvas.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  await takeScreenshot("network_arm_before");

  // The grab cursor shows where the target is.
  const box = (await canvas.boundingBox())!;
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
  assert.ok(grab, "the target shows a grab cursor");
  const before = await readSource();
  const readGap = () => page.locator(".cell .outputs > *").nth(1).textContent();
  await page.mouse.down();
  const times: number[] = [];
  for (let step = 1; step <= 5; step += 1) {
    const gap = await readGap();
    const start = Date.now();
    await page.mouse.move(grab.x - 14 * step, grab.y + 8 * step);
    await page.waitForFunction((old) => document.querySelectorAll(".cell .outputs > *")[1]?.textContent !== old, gap, { timeout: 20_000, polling: 10 });
    times.push(Date.now() - start);
  }
  if (process.env.TIMINGS) console.log(`the arm follows a move in ${times.join(", ")} ms`);
  await takeScreenshot("network_arm_dragging");
  await page.mouse.up();
  const after = await readSource();
  assert.notEqual(after, before, "the drag rewrites target");
  assert.match(after, /target = \[[-\d.]+, [-\d.]+, [-\d.]+\]/);
  assert.deepEqual(problems, []);
});
