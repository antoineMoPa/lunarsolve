// The Docs pane and help in Chrome, against a real lunarsolve --web.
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

const docsTab = () => page.locator(".fr-tab", { hasText: "Docs" });
const signature = () => page.locator(".docs-signature");

test("a click on a function in a cell shows its parameters", async () => {
  const cell = await runSource("unknown x\nderive(x^3)");
  await cell.locator("textarea").click({ position: { x: 30, y: 30 } });
  await page.waitForFunction(() => document.querySelector(".docs-signature")?.textContent === "derive(formula, unknown)");
  assert.equal(await page.locator(".docs-parameters th").first().textContent(), "formula");
  assert.match(await page.locator(".docs-pane").evaluate((pane) => getComputedStyle(pane).display), /^(?!none)/);
  await takeScreenshot("docs-derive");
});

test("a click on a name without docs keeps the pane", async () => {
  const cell = cells().first();
  await cell.locator("textarea").click({ position: { x: 105, y: 10 } });
  await page.waitForTimeout(100);
  assert.equal(await signature().textContent(), "derive(formula, unknown)");
});

test("help name prints the help and opens the pane", async () => {
  await page.locator(".fr-tab", { hasText: "Samples" }).click();
  const cell = await runSource("help gcd");
  assert.match((await cell.locator(".output-text").textContent()) ?? "", /^gcd\(a, b, \.\.\.\)/);
  await page.waitForFunction(() => document.querySelector(".docs-signature")?.textContent === "gcd(a, b, ...)");
  assert.ok(await page.locator(".docs-pane").isVisible());
});

test("the search filters the list, and an example runs", async () => {
  await docsTab().click();
  await page.locator(".docs-search").fill("prime");
  const names = await page.locator(".docs-chip").allTextContents();
  assert.ok(names.includes("is_prime") && !names.includes("derive"), names.join(" "));
  await page.locator(".docs-chip", { hasText: "next_prime" }).click();
  const count = await cells().count();
  await page.locator(".docs-example .button").click();
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected, count + 1);
  assert.match((await cells().nth(count).locator(".outputs").textContent()) ?? "", /101/);
  await takeScreenshot("docs-search");
  assert.deepEqual(problems, []);
});
