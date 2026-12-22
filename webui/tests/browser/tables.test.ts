// Pastes spreadsheet cells into the page, in Chrome, against a real lunarsolve --web.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

const program = fileURLToPath(new URL("../../../target/release/lunarsolve", import.meta.url));
let server: ChildProcess | undefined;
let browser: Browser | undefined;
let page: Page;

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
  browser = await chromium.launch({ channel: "chromium-headless-shell" });
  page = await browser.newPage({ viewport: { width: 1000, height: 900 } });
  await page.goto(url);
});

after(async () => {
  await browser?.close();
  server?.kill();
});

/** Sends a paste event, as Ctrl+V does with that clipboard. Without a listener that takes it, nothing changes. */
async function pasteText(text: string): Promise<void> {
  await page.locator(".new-input textarea").focus();
  await page.evaluate((text) => {
    const clipboardData = new DataTransfer();
    clipboardData.setData("text/plain", text);
    document.activeElement!.dispatchEvent(new ClipboardEvent("paste", { clipboardData, bubbles: true, cancelable: true }));
  }, text);
}

test("spreadsheet cells become a named table that column reads", async () => {
  const input = page.locator(".new-input textarea");
  await pasteText("year\tsales\n2024\t1,200\n2025\t\n");
  assert.equal(await input.inputValue(), 'table = [["year", "sales"],\n [2024, 1200],\n [2025, nothing]]');
  await input.press("Enter");
  await input.fill('column(table, "sales")');
  await input.press("Enter");
  const result = page.locator(".cell").nth(1);
  await result.locator(".katex").first().waitFor();
  assert.match(await result.textContent() ?? "", /1200/);
  assert.equal(await page.locator(".error").count(), 0);
});

test("a table pasted inside code is only the list, and undo takes it back", async () => {
  const input = page.locator(".new-input textarea");
  await input.fill("sum()");
  await input.press("ArrowLeft");
  await pasteText("1\t2\t3");
  assert.equal(await input.inputValue(), "sum([1, 2, 3])");
  await input.press("ControlOrMeta+z");
  assert.equal(await input.inputValue(), "sum()");
});

test("code pastes as it is", async () => {
  const input = page.locator(".new-input textarea");
  await input.fill("");
  await pasteText("for k in 1..3\n\tk\nend");
  assert.equal(await input.inputValue(), "");
});
