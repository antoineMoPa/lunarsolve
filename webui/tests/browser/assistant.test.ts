// An AI assistant in the notebook: MCP requests to a real lunarsolve --web, with the page open in Chrome.
// SCREENSHOTS=folder keeps the pictures that the assistant gets.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Page } from "playwright-core";

import { SAMPLES } from "../../src/samples/sample_list.ts";

const program = fileURLToPath(new URL("../../../target/release/lunarsolve", import.meta.url));
let server: ChildProcess | undefined;
let browser: Browser | undefined;
let page: Page;
let url: string;
const problems: string[] = [];

interface ToolResult { content: { type: string; text?: string; data?: string }[]; isError: boolean }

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
  browser = await chromium.launch({ channel: "chromium-headless-shell", args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
});

after(async () => {
  await browser?.close();
  server?.kill();
});

async function openNotebook(): Promise<Page> {
  const opened = await browser!.newPage({ viewport: { width: 1200, height: 900 } });
  opened.on("pageerror", (error) => problems.push(String(error)));
  opened.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  opened.on("dialog", (dialog) => void dialog.accept());
  const isListening = opened.waitForRequest((request) => request.url().endsWith("/api/assistant_wait"));
  await opened.goto(url);
  await isListening;
  return opened;
}

async function sendMessage(method: string, params: object): Promise<any> {
  const response = await fetch(`${url}/mcp`, {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }),
  });
  return ((await response.json()) as { result: unknown }).result;
}

const postAction = (action: string, body: object): Promise<Response> =>
  fetch(`${url}/api/${action}`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });

const callTool = (name: string, args: object = {}): Promise<ToolResult> => sendMessage("tools/call", { name, arguments: args });

async function readTool(name: string, args: object = {}): Promise<string> {
  const { content, isError } = await callTool(name, args);
  assert.equal(isError, false, content[0]?.text);
  return content[0]?.text ?? "";
}

async function addCell(source: string): Promise<{ id: string; text: string }> {
  const text = await readTool("add_cell", { source });
  return { id: /\[cell (\w+)\]/.exec(text)?.[1] ?? "", text };
}

/** Opens the picture in the page, to count its colors: an empty plot has few. */
async function countPictureColors(cell: string, name: string): Promise<number> {
  const { content: [picture] } = await callTool("view_cell", { cell });
  assert.equal(picture?.type, "image", picture?.text);
  const data = picture?.data ?? "";
  if (process.env.SCREENSHOTS) writeFileSync(join(process.env.SCREENSHOTS, `assistant-${name}.png`), Buffer.from(data, "base64"));
  return page.evaluate(async (source) => {
    const image = new Image();
    image.src = source;
    await image.decode();
    const canvas = new OffscreenCanvas(image.width, image.height);
    const context = canvas.getContext("2d")!;
    context.drawImage(image, 0, 0);
    return new Set(new Uint32Array(context.getImageData(0, 0, image.width, image.height).data.buffer)).size;
  }, `data:image/png;base64,${data}`);
}

test("speaks MCP", async () => {
  const started = await sendMessage("initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "1" } });
  assert.equal(started.protocolVersion, "2025-06-18");
  assert.equal((await sendMessage("tools/list", {})).tools.length, 5);
  const notified = await fetch(`${url}/mcp`, { method: "POST", headers: { "content-type": "application/json" }, body: '{"jsonrpc":"2.0","method":"notifications/initialized"}' });
  assert.equal(notified.status, 202);
  assert.equal((await fetch(`${url}/mcp`)).status, 405);
});

test("runs in a private session when no page is open", async () => {
  const text = await readTool("add_cell", { source: "1/3 + 1/6" });
  assert.match(text, /No notebook is open[^]*1\/2$/);
  assert.match(await readTool("read_notebook"), /> 1\/3 \+ 1\/6\n1\/2/);
  assert.equal((await callTool("view_cell", { cell: "private-1" })).isError, true);
  assert.match(await readTool("search_docs", { query: "eigenvalues" }), /^# Functions\n\neigenvalues\(/);
});

test("gives every function and every example", async () => {
  const { resources } = await sendMessage("resources/list", {});
  const readResource = async (name: string): Promise<string> => (await sendMessage("resources/read", { uri: `lunarsolve://${name}` })).contents[0].text;
  assert.deepEqual(resources.map((resource: { uri: string }) => resource.uri), ["lunarsolve://guide", "lunarsolve://functions", "lunarsolve://examples"]);
  const { session } = (await (await postAction("open", {})).json()) as { session: number };
  const { docs } = (await (await postAction("docs", { session })).json()) as { docs: { signature: string; name: string; group: string }[] };
  const [functions, examples, index] = [await readResource("functions"), await readResource("examples"), await readTool("search_docs")];
  assert.doesNotMatch(index, /^Internal:/m);
  const publicDocs = docs.filter((doc) => doc.group !== "Internal");
  for (const { signature, name } of publicDocs) {
    assert.ok(functions.includes(signature), signature);
    assert.ok(index.includes(name), name);
  }
  for (const { title, source } of SAMPLES) {
    assert.ok(examples.includes(source), title);
    assert.ok(index.includes(title), title);
  }
  // An assistant reads everything in parts: no group may be too long for one answer.
  for (const group of new Set([...publicDocs, ...SAMPLES].map((item) => item.group))) {
    const text = await readTool("search_docs", { group });
    assert.ok(text.length < 40_000, `${group} has ${text.length} characters`);
  }
  assert.match(await readTool("search_docs", { group: "Guide" }), /# Exact numbers/);
});

test("adds cells to the open notebook and reads them", async () => {
  page = await openNotebook();
  await page.locator(".new-input textarea").fill("my draft");
  const { text } = await addCell("a = 20\na + 1");
  assert.match(text, /21$/);
  assert.equal(await page.locator(".cell .assistant-mark:visible").count(), 1);
  assert.equal(await page.locator(".new-input textarea").inputValue(), "my draft");
  assert.match((await addCell("zz + 1")).text, /error: zz is not defined/);
  assert.match((await addCell("for k in 1..3")).text, /error: /);
  const notebook = await readTool("read_notebook");
  assert.equal(notebook.match(/\[cell /g)?.length, 3);
});

test("shows every line of a cell whose lines wrap", async () => {
  await addCell(`long = [${"123456789, ".repeat(30)}1]\nlength(long)`);
  const hidden = await page.locator(".cell textarea").last().evaluate((box) => box.scrollHeight - box.clientHeight);
  assert.equal(hidden, 0);
});

test("edits a cell, and tells which other cells fail", async () => {
  const base = await addCell("side = 3");
  await addCell("side^2");
  assert.match(await readTool("edit_cell", { cell: base.id, source: "other = 3" }), /Other cells with an error[^]*side is not defined/);
  await readTool("edit_cell", { cell: base.id, source: "side = 5" });
  assert.match(await readTool("read_notebook"), /> side\^2\n25/);
  const missing = await callTool("edit_cell", { cell: "nope", source: "1" });
  assert.match(missing.content[0]?.text ?? "", /there is no cell nope/);
});

test("adds cells in order when the assistant asks for many at once", async () => {
  const added = await Promise.all(["m1 = 1", "m2 = 2", "m3 = 3"].map((source) => addCell(source)));
  assert.equal(new Set(added.map((cell) => cell.id)).size, 3);
  assert.match((await addCell("m1 + m2 + m3")).text, /6$/);
});

const PICTURES: [name: string, source: string, minimumColors: number][] = [
  ["formula", "unknown x, y, z, c\nintegrate(x*exp(x))/2", 20],
  ["curves", "plot(sin(x), x/3)", 60],
  ["surface", "plot(x*y)", 300],
  ["fractal", "fractal(z^2 + c)", 300],
  ["animated", "unknown t\nplot(sin(2x + t))", 40],
  ["life", 'life("glider")', 4],
  ["scope", 'scope(schematic(voltage_source("in", 0, square(5, 100)), resistor("in", "out", 1e3), capacitor("out", 0, 2e-6), probe("in"), probe("out")))', 60],
  ["bloch", 'bloch(H * ket("0"))', 40],
];

test("takes pictures of results", async () => {
  for (const [name, source, minimumColors] of PICTURES) {
    const { id, text } = await addCell(source);
    assert.doesNotMatch(text, /error:/);
    const colors = await countPictureColors(id, name);
    assert.ok(colors >= minimumColors, `${name} has ${colors} colors`);
  }
});

test("takes pictures while the page is hidden and draws nothing by itself", async () => {
  // What a hidden page does: animation frames and size reports never come.
  await page.addInitScript(() => {
    window.requestAnimationFrame = () => Math.floor(Math.random() * 1e9);
    window.ResizeObserver = class { observe() {} unobserve() {} disconnect() {} };
  });
  const isListening = page.waitForRequest((request) => request.url().endsWith("/api/assistant_wait"));
  await page.evaluate(() => localStorage.clear());
  await page.reload();
  await isListening;
  for (const [name, source, minimumColors] of PICTURES) {
    const { id } = await addCell(source);
    const colors = await countPictureColors(id, `hidden-${name}`);
    assert.ok(colors >= minimumColors, `${name} has ${colors} colors`);
  }
});

test("uses the page that had the focus last, and notices when it closes", async () => {
  const other = await openNotebook();
  const count = await page.locator(".cell").count();
  const { id } = await addCell("123456");
  assert.equal(await other.locator(".assistant-mark:visible").count(), 1);
  assert.equal(await page.locator(".cell").count(), count);
  assert.ok(id);
  const isListening = page.waitForRequest((request) => request.url().endsWith("/api/assistant_wait"));
  await page.evaluate(() => window.dispatchEvent(new Event("focus")));
  await isListening;
  await addCell("654321");
  assert.equal(await page.locator(".cell").count(), count + 1);
  await other.close();
  await page.goto("about:blank");
  assert.match(await readTool("read_notebook"), /No notebook is open/);
});

test("no error in the page", () => assert.deepEqual(problems, []));
