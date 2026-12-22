// The samples of logic, sets, topology, graphs and calculus, in Chrome, against a real
// lunarsolve --web. SCREENSHOTS=folder keeps a picture of each.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

import { DATA_SAMPLES } from "../../src/samples/data_samples.ts";
import { CALCULUS_SAMPLES, FINANCE_SAMPLES, HEATMAP_SAMPLES, STRUCTURE_SAMPLES } from "../../src/samples/math_samples.ts";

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

for (const { group, title, source } of [...CALCULUS_SAMPLES, ...STRUCTURE_SAMPLES, ...DATA_SAMPLES, ...FINANCE_SAMPLES, ...HEATMAP_SAMPLES]) {
  test(`${group}: ${title}`, async () => {
    await page.getByRole("button", { name: "Remove every cell" }).click();
    await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
    await page.locator(".new-input textarea").fill(source);
    await page.locator(".new-input textarea").press("Enter");
    const cell = page.locator(".cell").first();
    await cell.locator(".katex, svg, canvas, .error").first().waitFor();
    assert.deepEqual(await cell.locator(".error, .katex-error").allTextContents(), []);
    const folder = process.env["SCREENSHOTS"];
    if (folder) await cell.screenshot({ path: join(folder, `${group}_${title}`.replaceAll(/\W+/g, "_") + ".png") });
  });
}

test("the page reported no error", () => {
  assert.deepEqual(problems, []);
});
