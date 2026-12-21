// Writes text cells in dist-static/ (npm run build:static), on a wide screen and on a phone.
// SCREENSHOTS=folder keeps pictures. STATIC_SITE=folder tests another build.

import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer, type Server } from "node:http";
import { extname, join, normalize } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type BrowserContextOptions, type Page } from "playwright-core";

const site = process.env.STATIC_SITE ?? fileURLToPath(new URL("../../dist-static/", import.meta.url));
const TYPES: Record<string, string> = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm",
};
let server: Server | undefined;
let browser: Browser | undefined;
let page: Page;
const problems: string[] = [];

async function openPage(options: BrowserContextOptions): Promise<Page> {
  const opened = await (await browser!.newContext(options)).newPage();
  opened.on("pageerror", (error) => problems.push(String(error)));
  opened.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  await opened.goto(`http://127.0.0.1:${(server!.address() as { port: number }).port}/`);
  return opened;
}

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
  browser = await chromium.launch({ channel: "chromium-headless-shell" });
  page = await openPage({ viewport: { width: 1000, height: 700 } });
});

after(async () => {
  await browser?.close();
  server?.close();
});

const readStored = (from: Page) => from.evaluate(() => JSON.parse(localStorage.getItem("lunarsolve.notebook") ?? "[]") as string[]);

async function takeScreenshot(from: Page, name: string): Promise<void> {
  if (process.env.SCREENSHOTS) await from.screenshot({ path: join(process.env.SCREENSHOTS, `text_${name}.png`) });
}

test("writes a text with formulas, then goes back to code", async () => {
  const input = page.locator(".new-input textarea");
  const textButton = page.locator(".text-button");
  await textButton.click();
  await input.fill("## The disk\nIts area is $\\pi r^2$, **exactly**. It costs $5 or $6:\n$$\\int_0^r 2\\pi s\\,ds$$\n- a bad one: $\\frac{1$");
  await takeScreenshot(page, "writing");
  await input.press("Enter");
  const text = page.locator(".cell .text-view");
  await text.locator("h2").waitFor();
  assert.equal(await text.locator(".katex").count(), 2);
  assert.equal(await text.locator(".text-formula .katex-display").count(), 1);
  assert.equal(await text.locator("strong").textContent(), "exactly");
  assert.match(await text.locator("p").first().textContent() ?? "", /\$5 or \$6/);
  assert.equal(await text.locator(".text-formula-error").textContent(), "$\\frac{1$");
  assert.equal(await textButton.getAttribute("aria-pressed"), "false");
  assert.match((await readStored(page))[0]!, /^# ## The disk\n# Its area/);

  await input.fill("1/3 + 1/6");
  await input.press("Enter");
  await page.locator(".cell .formula").waitFor();
  await takeScreenshot(page, "wide");
});

test("edits a text in its place, without running the notebook again", async () => {
  const cell = page.locator(".cell").first();
  const box = cell.locator("textarea");
  await page.locator(".cell .formula").evaluate((formula) => formula.setAttribute("data-old", ""));
  await cell.locator("h2").click();
  assert.match(await box.inputValue(), /^## The disk\nIts area/);
  await box.fill("New $x$");
  await page.locator(".new-input textarea").click();
  assert.equal(await cell.locator(".text-view .katex").count(), 1);
  assert.equal(await box.isVisible(), false);
  assert.equal((await readStored(page))[0], "# New $x$");
  assert.equal(await page.locator(".formula[data-old]").count(), 1);

  await cell.locator(".text-view").click();
  await box.fill("lost");
  await box.press("Escape");
  assert.match(await cell.locator(".text-view").textContent() ?? "", /^New/);
  assert.equal((await readStored(page))[0], "# New $x$");
});

test("keeps the text after a reload", async () => {
  await page.reload();
  await page.locator(".cell .text-view .katex").waitFor();
  assert.equal(await page.locator(".cell").count(), 2);
});

test("shows a comment as text, and code with a comment as code", async () => {
  const input = page.locator(".new-input textarea");
  for (const [index, source] of ["# typed $y$", "# half\n1/2"].entries()) {
    await input.fill(source);
    await input.press("Enter");
    await page.locator(".cell").nth(2 + index).waitFor();
  }
  assert.ok(await page.locator(".cell").nth(2).locator(".text-view .katex").isVisible());
  assert.equal(await page.locator(".cell").nth(3).locator(".text-view").isVisible(), false);
  assert.equal(await page.locator(".cell").nth(3).locator("textarea").inputValue(), "# half\n1/2");
});

test("writes text on a phone, with keys for LaTeX", async () => {
  const phone = await openPage({ viewport: { width: 390, height: 760 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
  const tapKey = (name: string) => phone.locator(".key-strip").getByRole("button", { name, exact: true }).tap();
  await phone.locator(".text-button").tap();
  await phone.keyboard.type("Half is ");
  await tapKey("$");
  await tapKey("\\frac{");
  await phone.keyboard.type("1}{2}");
  await tapKey("$");
  await takeScreenshot(phone, "phone_writing");
  await phone.locator(".new-input .enter-button").tap();
  await phone.locator(".cell .text-view .katex").waitFor();
  await phone.getByRole("button", { name: "Show the Samples pane" }).tap();
  await phone.locator("button.sample", { hasText: "Text with formulas" }).tap();
  await phone.locator(".cell .text-formula .katex").waitFor();
  assert.equal(await phone.locator(".text-formula-error").count(), 0);
  await takeScreenshot(phone, "phone");
  await phone.locator(".cell h1").tap();
  assert.ok(await phone.locator(".text-cell.editing .enter-button").isVisible());
  await takeScreenshot(phone, "phone_editing");
});

test("has no errors", () => assert.deepEqual(problems, []));
