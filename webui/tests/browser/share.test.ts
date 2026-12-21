// Shares notebooks as links in Chrome, against a real lunarsolve --web.
// SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

const program = fileURLToPath(new URL("../../../target/release/lunarsolve", import.meta.url));
const CELLS = ["a = 5", "# π ≈ 3\na * 10"];
let server: ChildProcess | undefined;
let browser: Browser | undefined;
let url: string;
let link: string;
const problems: string[] = [];

before(async () => {
  const started = spawn(program, ["--web", "--port", "0"], { stdio: ["ignore", "pipe", "inherit"] });
  server = started;
  url = await new Promise<string>((resolve, reject) => {
    started.once("exit", () => reject(new Error("the server ended")));
    started.stdout.on("data", (text: Buffer) => {
      const found = /http:\S+/.exec(String(text));
      if (found) resolve(found[0]);
    });
  });
  browser = await chromium.launch({ channel: "chromium-headless-shell" });
});

after(async () => {
  await browser?.close();
  server?.kill();
});

/** Each person has their own storage. */
async function openPageAsNewPerson(address: string): Promise<Page> {
  const context = await browser!.newContext({ viewport: { width: 1000, height: 700 } });
  await context.grantPermissions(["clipboard-read", "clipboard-write"]);
  const page = await context.newPage();
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  await page.goto(address);
  return page;
}

async function runSource(page: Page, source: string): Promise<void> {
  const count = await page.locator(".cell").count();
  await page.locator(".new-input textarea").fill(source);
  await page.locator(".new-input textarea").press("Enter");
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected, count + 1);
}

const listSources = (page: Page) => page.locator(".cell textarea").evaluateAll((inputs) => inputs.map((input) => (input as HTMLTextAreaElement).value));
const clickShare = (page: Page) => page.getByRole("button", { name: "Copy a link that holds this notebook" }).click();
const waitForResult = (page: Page, text: string) => page.locator(".katex-mathml", { hasText: text }).waitFor({ state: "attached" });

test("copies a link to this same page", async () => {
  const page = await openPageAsNewPerson(url);
  await clickShare(page);
  await page.locator(".notice", { hasText: "nothing to share" }).waitFor();
  for (const cell of CELLS) await runSource(page, cell);
  await clickShare(page);
  await page.getByText("Link copied").waitFor();
  if (process.env.SCREENSHOTS) await page.screenshot({ path: join(process.env.SCREENSHOTS, "share.png") });
  link = await page.evaluate(() => navigator.clipboard.readText());
  assert.ok(link.startsWith(`${page.url()}#sheet=`), link);
  await page.getByText("Share", { exact: true }).waitFor();
});

test("opens a link, runs it and keeps later edits after a reload", async () => {
  const page = await openPageAsNewPerson(link);
  await waitForResult(page, "50");
  assert.deepEqual(await listSources(page), CELLS);
  assert.ok(!page.url().includes("#"));
  await runSource(page, "a + 2");
  await page.reload();
  await waitForResult(page, "50");
  assert.deepEqual(await listSources(page), [...CELLS, "a + 2"]);
});

test("asks before it replaces the cells of the person", async () => {
  const page = await openPageAsNewPerson(url);
  await runSource(page, "1 + 2");
  // The page is open already: only the hash changes.
  const openLink = async (answer: "accept" | "dismiss") => {
    const asked = page.waitForEvent("dialog").then(async (dialog) => {
      const message = dialog.message();
      await dialog[answer]();
      return message;
    });
    await page.evaluate((hash) => { location.hash = hash; }, new URL(link).hash);
    assert.match(await asked, /Replace your notebook/);
  };
  await openLink("dismiss");
  assert.deepEqual(await listSources(page), ["1 + 2"]);
  await openLink("accept");
  await waitForResult(page, "50");
  assert.deepEqual(await listSources(page), CELLS);
});

test("says that a link is damaged, and keeps the cells", async () => {
  const page = await openPageAsNewPerson(url);
  await runSource(page, "1 + 2");
  await page.goto("about:blank");
  await page.goto(url + new URL(link).hash.slice(0, -4));
  await page.locator(".notice", { hasText: "damaged" }).waitFor();
  assert.deepEqual(await listSources(page), ["1 + 2"]);
});

test("the page logs no errors", () => assert.deepEqual(problems, []));
