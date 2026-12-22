// The lessons that build an IK solver and a network trainer, and the robotics samples, opened from the Samples pane in Chrome: each one opens as several cells, and the arm
// of the solver written in the sheet follows a dragged target. SCREENSHOTS=folder keeps a picture of each.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

import { NETWORK_SAMPLES } from "../../src/samples/network_samples.ts";
import { ROBOTICS_SAMPLES } from "../../src/samples/robotics_samples.ts";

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
  page = await browser.newPage({ viewport: { width: 1400, height: process.env.SCREENSHOTS ? 2400 : 1100 } });
  page.setDefaultTimeout(20_000);
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("dialog", (dialog) => void dialog.accept());
  await page.goto(url);
});

after(async () => {
  await browser?.close();
  server?.kill();
});

async function openSample(title: string): Promise<void> {
  await page.getByRole("button", { name: "Remove every cell" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
  const button = page.getByRole("button", { name: `Run: ${title}`, exact: true });
  await button.click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length > 0 && !document.querySelector("button.sample.running"));
}

async function takeScreenshot(name: string): Promise<void> {
  const folder = process.env.SCREENSHOTS;
  if (!folder) return;
  await page.waitForTimeout(400);
  const notebook = page.locator(".cell").first().locator("xpath=..");
  await notebook.screenshot({ path: join(folder, `${name.replaceAll(/\W+/g, "_")}.png`) });
}

for (const { title, source } of [...ROBOTICS_SAMPLES, ...NETWORK_SAMPLES]) {
  test(`opens "${title}" as several cells, with no error`, async () => {
    await openSample(title);
    const cellCount = await page.locator(".cell").count();
    assert.ok(cellCount > 1, "an empty line starts a new cell");
    assert.deepEqual(await page.locator(".cell .error, .cell .katex-error").allTextContents(), []);
    if (source.includes("draw(")) assert.ok(await page.locator(".cell canvas, .cell svg").count() > 0, "the picture shows");
    await takeScreenshot(title);
  });
}

test("shows the first cell of a sample, not the last", async () => {
  await openSample("8. The full solver in 3D");
  const top = await page.locator(".cell").first().evaluate((cell) => cell.getBoundingClientRect().top);
  assert.ok(top >= 0 && top < 400, `the first cell starts at ${top}`);
});

test("the solver of lesson 8 follows a dragged target", async () => {
  await openSample("8. The full solver in 3D");
  const canvas = page.locator(".cell canvas").first();
  await canvas.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  // The grab cursor shows where the target is. The search runs in the page: one call per spot would take 20 s.
  const grab = await canvas.evaluate((element) => {
    const box = element.getBoundingClientRect();
    for (let y = box.top + 4; y < box.bottom; y += 6) {
      for (let x = box.left + 4; x < box.right; x += 6) {
        element.dispatchEvent(new PointerEvent("pointermove", { clientX: x, clientY: y, bubbles: true }));
        if ((element as HTMLElement).style.cursor === "grab") return { x, y };
      }
    }
    return null;
  });
  assert.ok(grab, "the target shows a grab cursor");
  const cell = page.locator(".cell").filter({ has: page.locator("canvas") }).first();
  const readAngles = () => cell.locator(".outputs > *").first().textContent();
  const before = await readAngles();
  await page.mouse.move(grab.x, grab.y);
  await page.mouse.down();
  await page.mouse.move(grab.x - 30, grab.y + 15, { steps: 3 });
  await page.waitForFunction((old) => {
    const cell = [...document.querySelectorAll(".cell")].find((cell) => cell.querySelector("canvas"));
    return cell?.querySelector(".outputs > *")?.textContent !== old;
  }, before);
  await page.mouse.up();
  await takeScreenshot("dragged");
  assert.deepEqual(problems, []);
});
