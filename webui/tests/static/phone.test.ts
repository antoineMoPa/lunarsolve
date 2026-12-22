// Uses dist-static/ (npm run build:static) on the screen of a phone: the page is a chat, without frames.
// SCREENSHOTS=folder keeps pictures. STATIC_SITE=folder tests another build.

import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer, type Server } from "node:http";
import { extname, join, normalize } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

const site = process.env.STATIC_SITE ?? fileURLToPath(new URL("../../dist-static/", import.meta.url));
const TYPES: Record<string, string> = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm",
};
const PHONE = { width: 390, height: 760 };
let server: Server | undefined;
let browser: Browser | undefined;
let page: Page;
const problems: string[] = [];

before(async () => {
  server = createServer(async (request, response) => {
    const path = new URL(request.url ?? "/", "http://localhost").pathname;
    const name = normalize(path.slice(1).replace(/(^|\/)$/, "$1index.html"));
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
  const context = await browser.newContext({ viewport: PHONE, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
  page = await context.newPage();
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.on("dialog", (dialog) => void dialog.accept());
  await page.goto(`http://127.0.0.1:${port}/`);
});

after(async () => {
  await browser?.close();
  server?.close();
});

const newInput = () => page.locator(".new-input textarea");
const enterButton = () => page.locator(".new-input .enter-button");
const cells = () => page.locator(".cell");
const stripKey = (name: string) => page.locator(".key-strip").getByRole("button", { name, exact: true });

async function waitForCellCount(count: number): Promise<Locator> {
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected
    && !document.querySelector(".pending-cell, .cell.waiting"), count, { timeout: 30000 });
  return cells().nth(count - 1);
}

async function takeScreenshot(name: string): Promise<void> {
  if (!process.env.SCREENSHOTS) return;
  await page.waitForTimeout(400);
  await page.screenshot({ path: join(process.env.SCREENSHOTS, `phone_${name}.png`) });
}

const readPageOverflow = () => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);

test("shows a chat without frames, and the input at the bottom", async () => {
  assert.equal(await page.locator(".fr-frame").count(), 0);
  const box = (await newInput().boundingBox())!;
  assert.ok(box.y > PHONE.height - 90, `the input is at ${box.y}`);
  assert.equal(await readPageOverflow(), 0);
  await takeScreenshot("empty");
});

test("runs the code with the Enter button, and keeps the keyboard open", async () => {
  await newInput().tap();
  await newInput().pressSequentially("1/3 + 1/6");
  await enterButton().tap();
  const cell = await waitForCellCount(1);
  assert.match(await cell.locator(".katex-mathml").first().textContent() ?? "", /1\s*2/);
  assert.equal(await newInput().inputValue(), "");
  assert.ok(await newInput().evaluate((box) => document.activeElement === box));
});

test("types signs and any function of the language with the keys", async () => {
  await stripKey("unknown").tap();
  await newInput().pressSequentially("x");
  await stripKey("new line").tap();
  await newInput().pressSequentially("deri");
  await stripKey("derive").first().tap();
  await newInput().pressSequentially("x");
  await stripKey("^").tap();
  await newInput().pressSequentially("3");
  await takeScreenshot("typing");
  await stripKey(")").tap();
  assert.equal(await newInput().inputValue(), "unknown x\nderive(x^3)");
  await enterButton().tap();
  const cell = await waitForCellCount(2);
  assert.match(await cell.locator(".katex-mathml").last().textContent() ?? "", /3/);
});

test("changes an earlier cell with its own Enter button", async () => {
  await cells().first().locator("textarea").tap();
  await cells().first().locator("textarea").fill("1/4 + 1/2");
  await takeScreenshot("edit");
  await cells().first().locator(".enter-button").tap();
  await page.waitForFunction(() => /3\s*4/.test(document.querySelector(".cell .katex-mathml")?.textContent ?? ""));
  // A tap on a name opens no sheet over the cell.
  assert.equal(await page.locator(".phone-sheet").isVisible(), false);
});

test("runs a sample from its sheet, and shows the answer", async () => {
  await page.getByRole("button", { name: "Show the Samples pane" }).tap();
  await page.getByRole("searchbox", { name: "Filter samples" }).fill("circumcircle");
  await takeScreenshot("samples");
  await page.locator("button.sample:visible").first().tap();
  assert.equal(await page.locator(".phone-sheet").isVisible(), false);
  // The sample opens as 3 cells: the corners, the centers, the picture.
  const cell = await waitForCellCount(5);
  await cell.locator("canvas, svg").first().waitFor();
  await takeScreenshot("picture");
  assert.equal(await readPageOverflow(), 0);
});

test("lists every function in the Docs sheet, and runs an example", async () => {
  await page.locator(".top-bar a.button", { hasText: /^Docs$/ }).tap();
  assert.ok(await page.locator(".docs-chip").count() > 100);
  await page.locator(".docs-chip", { hasText: /^integrate$/ }).tap();
  await takeScreenshot("docs");
  await page.locator(".docs-example button").tap();
  assert.equal(await page.locator(".phone-sheet").isVisible(), false);
  await waitForCellCount(6);
  await takeScreenshot("answer");
});

test("keeps the file actions in a menu", async () => {
  const save = page.getByRole("button", { name: "Save as a .math file" });
  assert.equal(await save.isVisible(), false);
  await page.getByRole("button", { name: "Notebook menu" }).tap();
  assert.ok(await save.isVisible());
  await takeScreenshot("menu");
  await page.locator(".app-name").evaluate((link) => link.parentElement!.click());
  assert.equal(await save.isVisible(), false);
});

test("goes to the frames on a wide screen and back, with the same cells", async () => {
  await page.setViewportSize({ width: 1100, height: 800 });
  await page.locator(".fr-frame").first().waitFor();
  assert.equal(await page.locator(".fr-frame .notebook .cell").count(), 6);
  assert.ok(await page.locator(".samples-pane").isVisible());
  assert.equal(await page.locator(".key-strip, .enter-button:visible").count(), 0);
  await takeScreenshot("wide");
  await page.setViewportSize(PHONE);
  await page.locator(".phone-chat .cell").first().waitFor();
  assert.equal(await page.locator(".fr-frame:visible").count(), 0);
  assert.equal(await cells().count(), 6);
});

test("has no errors", () => assert.deepEqual(problems, []));
