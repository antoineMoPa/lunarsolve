// Uses dist-static/ (npm run build:static): the docs pages under a sub-path, like GitHub Pages.
// The engine runs in each page and draws the results. SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { createServer, type Server } from "node:http";
import { extname, join, normalize } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

const site = fileURLToPath(new URL("../../dist-static/", import.meta.url));
const SUB_PATH = "/lunarsolve/";
const TYPES: Record<string, string> = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm", ".md": "text/markdown", ".txt": "text/plain",
};
const SITE_URL = "https://antoinemopa.github.io/lunarsolve/";
let server: Server | undefined;
let browser: Browser | undefined;
let address = "";

before(async () => {
  server = createServer(async (request, response) => {
    const path = new URL(request.url ?? "/", "http://localhost").pathname;
    if (!path.startsWith(SUB_PATH)) return void response.writeHead(404).end("outside of the sub-path");
    const name = normalize(decodeURIComponent(path.slice(SUB_PATH.length)).replace(/(^|\/)$/, "$1index.html"));
    try {
      const body = await readFile(join(site, name));
      response.writeHead(200, { "content-type": TYPES[extname(name)] ?? "application/octet-stream" }).end(body);
    } catch {
      response.writeHead(404).end("not found");
    }
  });
  await new Promise<void>((resolve) => server!.listen(0, "127.0.0.1", resolve));
  address = `http://127.0.0.1:${(server.address() as { port: number }).port}${SUB_PATH}`;
  // The headless shell opens no window, so the tests never take the focus.
  browser = await chromium.launch({ channel: "chromium-headless-shell", args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
});

after(async () => {
  await browser?.close();
  server?.close();
});

/** Opens a docs page and waits until the engine replaced every placeholder. */
async function openDocsPage(path: string): Promise<{ page: Page; problems: string[] }> {
  const page = await browser!.newPage({ viewport: { width: 1200, height: 900 } });
  const problems: string[] = [];
  page.on("pageerror", (error) => problems.push(error.message));
  page.on("console", (message) => { if (message.type() === "error") problems.push(message.text()); });
  page.on("response", (response) => { if (response.status() >= 400) problems.push(`${response.status()} ${response.url()}`); });
  await page.goto(address + path);
  await page.waitForFunction(() => document.querySelectorAll(".run-waiting").length === 0 && document.querySelectorAll(".run.running").length === 0, null, { timeout: 60_000 });
  await page.waitForTimeout(300);
  if (process.env.SCREENSHOTS) {
    // Chrome refuses a picture of a very long page, such as the guide: those keep the first screen.
    const fullPage = await page.evaluate(() => document.body.scrollHeight < 12_000);
    await page.screenshot({ path: join(process.env.SCREENSHOTS, `docs-${path.replaceAll("/", "_") || "home"}.png`), fullPage });
  }
  return { page, problems };
}

test("an example page draws its plot with the engine and keeps its text", async () => {
  const { page, problems } = await openDocsPage("docs/examples/calculus/area-under-the-bell-curve/");
  assert.equal(await page.locator("h1").textContent(), "Area under the bell curve");
  assert.match(await page.locator(".docs-summary").textContent() ?? "", /\S/);
  assert.equal(await page.locator(".run-outputs canvas.plot-canvas").count(), 1);
  assert.match(await page.locator(".run-outputs .formula").last().textContent() ?? "", /π/);
  assert.equal(await page.locator(".run-outputs .error").count(), 0);
  assert.deepEqual(problems, []);
  await page.close();
});

test("a function page runs its example, and the reader can edit and run it again", async () => {
  const { page, problems } = await openDocsPage("docs/functions/expand/");
  assert.match(await page.locator("h1").textContent() ?? "", /expand\(/);
  await page.getByRole("button", { name: "Edit the code, then run it" }).click();
  await page.locator(".run-editor").fill("unknown y\nexpand((y + 2)^2)");
  await page.getByRole("button", { name: "Run the code" }).click();
  await page.waitForFunction(() => document.querySelector(".run-outputs")?.textContent?.includes("4"));
  assert.match(await page.locator(".run-outputs").textContent() ?? "", /y/);
  assert.deepEqual(problems, []);
  await page.close();
});

test("the guide runs every block without an error", async () => {
  const { page, problems } = await openDocsPage("docs/guide/");
  assert.ok(await page.locator(".run").count() > 10);
  // Every cell shows one result, under its code.
  const counts = await page.locator(".run-cell .run-outputs").evaluateAll((all) => all.map((outputs) => outputs.children.length));
  assert.ok(counts.length > 100, `${counts.length} cells`);
  assert.equal(Math.max(...counts), 1);
  // Reading files needs lunarsolve itself: the README says so next to load_image.
  const errors = (await page.locator(".run-outputs .error").allTextContents()).filter((error) => !error.includes("not available in the browser"));
  assert.deepEqual(errors, []);
  assert.deepEqual(problems, []);
  await page.close();
});

test("an example with text shows each cell with its own results, and the reader can edit it", async () => {
  const { page, problems } = await openDocsPage("docs/examples/robotics-build-an-ik-solver/8-the-full-solver-in-3d/");
  assert.ok(await page.locator(".run-cell .text-view").count() >= 3, "the text cells show as text");
  assert.equal(await page.locator(".run-cell canvas").count() > 0, true);
  const cells = await page.locator(".run-cell").count();
  await page.getByRole("button", { name: "Edit the code, then run it" }).click();
  await page.getByRole("button", { name: "Run the code" }).click();
  await page.waitForFunction(() => document.querySelector(".run:not(.running) .run-editor[hidden]"));
  assert.equal(await page.locator(".run-cell").count(), cells, "the same code gives the same cells");
  assert.equal(await page.locator(".run-outputs .error").count(), 0);
  assert.deepEqual(problems, []);
  await page.close();
});

test("the indexes link to every page, and each link resolves", async () => {
  for (const index of ["docs/", "docs/examples/", "docs/functions/"]) {
    const { page, problems } = await openDocsPage(index);
    const links = await page.locator(".docs-main a[href]").evaluateAll((anchors) => anchors.map((anchor) => (anchor as HTMLAnchorElement).href));
    for (const link of links.filter((href) => href.startsWith(address))) {
      const file = new URL(link).pathname.slice(SUB_PATH.length).replace(/(^|\/)$/, "$1index.html");
      assert.ok(existsSync(join(site, decodeURIComponent(file))), `${index} links to a missing ${file}`);
    }
    assert.deepEqual(problems, []);
    await page.close();
  }
});

test("llms.txt links to a Markdown copy of every page, and every copy exists", () => {
  const llms = readFileSync(join(site, "llms.txt"), "utf8");
  const links = [...llms.matchAll(/\]\((https?:[^)]+)\)/g)].map((match) => match[1]!);
  assert.ok(links.length > 600, `only ${links.length} links`);
  for (const link of links) {
    assert.ok(link.startsWith(SITE_URL), link);
    assert.ok(existsSync(join(site, decodeURIComponent(link.slice(SITE_URL.length)))), `missing ${link}`);
  }
  for (const file of ["llms-full.txt", "AGENTS.md", "sitemap.xml", "robots.txt"]) assert.ok(existsSync(join(site, file)), file);
});

test("the Docs button of the notebook opens the docs site", async () => {
  const page = await browser!.newPage({ viewport: { width: 1200, height: 900 } });
  await page.goto(address);
  await page.locator(".top-bar a.button", { hasText: /^Docs$/ }).click();
  await page.waitForURL(`${address}docs/`);
  assert.ok(await page.locator(".docs-top .docs-name").isVisible());
  await page.close();
});
