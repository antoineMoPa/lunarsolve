// Uses the page in Chrome, against a real lunarsolve --web.
// SCREENSHOTS=folder keeps pictures of the plots.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { crc32, deflateSync } from "node:zlib";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

// npm run test:browser builds it first.
const program = fileURLToPath(new URL("../../../target/release/lunarsolve", import.meta.url));
let server: ChildProcess | undefined;
let browser: Browser | undefined;
let page: Page;
let url: string;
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
  browser = await chromium.launch({ channel: "chromium-headless-shell", args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  page = await browser.newPage({ viewport: { width: 1000, height: 900 } });
  page.on("pageerror", (error) => problems.push(String(error)));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.on("dialog", (dialog) => void dialog.accept());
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

/** How many different colors a plot has: an empty one has few. */
const countCanvasColors = (cell: Locator) => cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => {
  const { data } = canvas.getContext("2d")!.getImageData(0, 0, canvas.width, canvas.height);
  return new Set(new Uint32Array(data.buffer)).size;
});

test("the app title opens the GitHub repository in a new tab", async () => {
  const repository = "https://github.com/antoineMoPa/lunarsolve";
  await page.context().route(`${repository}**`, (route) => route.fulfill({ contentType: "text/html", body: "repository" }));
  const [tab] = await Promise.all([page.waitForEvent("popup"), page.locator(".app-name").click()]);
  await tab.waitForURL(repository);
  await tab.close();
  await page.locator(".app-name").hover();
  await takeScreenshot("title-link");
});

test("shows formulas with KaTeX", async () => {
  assert.ok(await page.locator(".input-hint").isVisible());
  await takeScreenshot("empty");
  await runSource("unknown x, y, z");
  const cell = await runSource("integrate(x*exp(x)) / 2");
  assert.equal(await cell.locator(".katex").count(), 1);
  const lines = await runSource("print(1/3)\nprint(\"a_b\")\nsqrt(x^2 + 1)/(2*y_1)".replace("y_1", "y"));
  assert.equal(await lines.locator(".katex").count(), 2);
  assert.equal(await lines.locator(".output-text").textContent(), "a_b");
  assert.ok(!(await page.locator(".input-hint").isVisible()));
  await takeScreenshot("formulas");
});

test("shows matrices as KaTeX matrices", async () => {
  await runSource("unknown a, b, c, d");
  const cell = await runSource("inverse([[a, b], [c, d]])");
  await cell.locator(".katex").waitFor();
  assert.ok((await cell.locator(".katex .mtable").count()) >= 1, "the matrix is a table");
  assert.ok((await cell.locator(".katex .delimsizing, .katex .minner").count()) >= 1, "it has brackets");
  await takeScreenshot("matrix");
});

test("adds a line inside an unfinished block", async () => {
  await newInput().fill("function double(n)");
  await newInput().press("Enter");
  await page.waitForFunction(() => document.querySelector<HTMLTextAreaElement>(".new-input textarea")?.value.endsWith("\n"));
  await newInput().pressSequentially("return 2n");
  await newInput().press("Shift+Enter");
  await newInput().pressSequentially("end");
  await newInput().press("Enter");
  await page.waitForFunction(() => document.querySelector<HTMLTextAreaElement>(".new-input textarea")?.value === "");
  const cell = await runSource("double(21)");
  assert.match((await cell.locator(".katex-mathml").textContent()) ?? "", /42/);
});

test("draws and moves curves", async () => {
  const cell = await runSource("plot([sin(x), 1/x, x/3])");
  await takeScreenshot("curves");
  assert.ok((await countCanvasColors(cell)) > 20);
  const canvas = cell.locator("canvas");
  await canvas.scrollIntoViewIfNeeded();
  const box = await canvas.boundingBox();
  assert.ok(box);
  await page.mouse.move(box.x + box.width * 0.75, box.y + 100);
  await page.waitForSelector(".plot-tooltip:not([hidden])");
  const readings = await cell.locator(".plot-tooltip-row").allTextContents();
  assert.equal(readings.length, 4);
  assert.match(readings[0] ?? "", /^5(\.0\d*)?x$|^4\.9\d*x$/);
  await takeScreenshot("curves_tooltip");
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.25, box.y + 140, { steps: 5 });
  await page.mouse.up();
  await page.waitForTimeout(200);
  assert.match((await cell.locator(".plot-tooltip-row").allTextContents())[0] ?? "", /^5(\.0\d*)?x$|^4\.9\d*x$/);
  await takeScreenshot("curves_moved");
});

test("draws equations", async () => {
  const cell = await runSource("plot([x^2 + y^2 == 4, y == x^3 - x])");
  // On a busy computer the plot can take a while to draw.
  const deadline = Date.now() + 10_000;
  while ((await countCanvasColors(cell)) <= 20 && Date.now() < deadline) await page.waitForTimeout(100);
  await takeScreenshot("equations");
  assert.ok((await countCanvasColors(cell)) > 20);
});

test("draws surfaces", async () => {
  const surfaces: [name: string, source: string][] = [
    ["sphere", "plot(x^2 + y^2 + z^2 == 4)"],
    ["heights", "plot(sin(x)*cos(y))"],
    ["heart", "plot((x^2 + 9/4*y^2 + z^2 - 1)^3 == x^2*z^3 + 9/80*y^2*z^3)"],
    ["steep_heights", "plot(1/(x*y))"],
    ["two_surfaces", "plot([x^2 + y^2 - z^2 == 1, z == x/2], -3, 3)"],
  ];
  for (const [name, source] of surfaces) {
    const cell = await runSource(source);
    await page.waitForTimeout(400);
    await cell.scrollIntoViewIfNeeded();
    await takeScreenshot(name);
    assert.equal(await cell.locator(".plot-message:not([hidden])").count(), 0);
    assert.ok((await countCanvasColors(cell)) > 200, name);
  }
});

test("draws heat maps, reads their values and shows a volume", async () => {
  const flat = await runSource("heatmap(x*y, -2, 2)");
  await flat.scrollIntoViewIfNeeded();
  await page.waitForTimeout(400);
  assert.ok((await countCanvasColors(flat)) > 200);
  assert.ok((await flat.locator(".color-bar-labels span").count()) >= 3);
  const map = (await flat.locator("canvas").boundingBox())!;
  assert.ok(Math.abs(map.width - map.height) < 2, "equal ranges make a square");
  await page.mouse.move(map.x + map.width * 0.75, map.y + map.height * 0.25);
  await page.waitForTimeout(100);
  const readings = (await flat.locator(".plot-tooltip-row strong").allTextContents()).map(Number);
  assert.ok(Math.abs(readings[2]! - readings[0]! * readings[1]!) < 0.01, readings.join(" "));
  await takeScreenshot("heatmap");

  const volume = await runSource("heatmap(x*y*z)");
  await volume.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  const readPicture = () => volume.locator("canvas").evaluate((canvas: HTMLCanvasElement) => canvas.toDataURL());
  const readMode = (cell: Locator) => cell.locator(".plot-modes [aria-pressed=true]").textContent();
  assert.equal(await readMode(volume), "cloud", "the middle cuts of x*y*z are empty");
  await volume.getByRole("button", { name: "Three cuts" }).click();
  await page.waitForTimeout(200);
  assert.equal(await volume.locator(".plot-cut:visible").count(), 3);
  const cuts = await readPicture();
  await volume.getByLabel("Cut along x").fill("0.2");
  await page.waitForTimeout(200);
  assert.notEqual(await readPicture(), cuts, "the slider moves the cut");
  await takeScreenshot("volume_cuts");
  await volume.getByRole("button", { name: "A solid" }).click();
  await page.waitForTimeout(200);
  const solid = await readPicture();
  assert.ok((await countCanvasColors(volume)) > 200);
  await takeScreenshot("volume_surface");
  const space = (await volume.locator("canvas").boundingBox())!;
  await page.mouse.move(space.x + space.width * 0.53, space.y + space.height * 0.4);
  await page.waitForTimeout(100);
  const spot = (await volume.locator(".plot-tooltip-row strong").allTextContents()).map((text) => Number(text.replace("−", "-")));
  assert.ok(Math.abs(spot[0]! * spot[1]! * spot[2]! - spot[3]!) < 2, spot.join(" "));
  await volume.getByLabel("Level of the surface").fill("0.8");
  await page.waitForTimeout(200);
  const smaller = await readPicture();
  assert.notEqual(smaller, solid, "the slider moves the surface");
  await volume.getByRole("button", { name: "See through" }).click();
  await page.waitForTimeout(200);
  assert.notEqual(await readPicture(), smaller);
  await takeScreenshot("volume_cloud");

  const orbital = await runSource("heatmap(z*exp(-sqrt(x^2 + y^2 + z^2)), -8, 8)");
  await page.waitForTimeout(500);
  assert.equal(await readMode(orbital), "cloud", "an orbital fades out before the sides");
  const waves = await runSource("heatmap(sin(x)*cos(y) + sin(y)*cos(z) + sin(z)*cos(x))");
  await page.waitForTimeout(500);
  assert.equal(await readMode(waves), "cuts", "waves fill the box");

  const ball = await runSource("unknown theta, phi; plot_spherical(cos(theta), 1)");
  await ball.scrollIntoViewIfNeeded();
  await page.waitForTimeout(500);
  const box = (await ball.locator("canvas").boundingBox())!;
  await page.mouse.move(box.x + box.width / 2, box.y + box.height * 0.4);
  await page.waitForTimeout(100);
  const [, , z, value] = (await ball.locator(".plot-tooltip-row strong").allTextContents()).map((text) => Number(text.replace("−", "-")));
  assert.ok(Math.abs(z! - value!) < 0.01, `${z} ${value}`);
  await takeScreenshot("spherical");
});

/** A 64 by 64 gray PNG: a white ring on a dark gradient. */
function writeRingPng(path: string): void {
  const size = 64;
  const rows = Buffer.alloc(size * (size + 1));
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const distance = Math.hypot(x - 31.5, y - 31.5);
      rows[y * (size + 1) + 1 + x] = Math.abs(distance - 20) < 3 ? 255 : 20 + x;
    }
  }
  const chunk = (type: string, data: Buffer) => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    const checksum = Buffer.alloc(4);
    checksum.writeUInt32BE(crc32(body));
    return Buffer.concat([length, body, checksum]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size, 0);
  header.writeUInt32BE(size, 4);
  header.writeUInt8(8, 8); // bit depth
  header.writeUInt8(0, 9); // gray
  writeFileSync(path, Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk("IHDR", header), chunk("IDAT", deflateSync(rows)), chunk("IEND", Buffer.alloc(0)),
  ]));
}

/** The different colors of the first canvas of a cell. */
const countColorsOfImage = (image: Locator) => image.evaluate((canvas: HTMLCanvasElement) => {
  const { data } = canvas.getContext("2d")!.getImageData(0, 0, canvas.width, canvas.height);
  return new Set(new Uint32Array(data.buffer)).size;
});

test("shows an image, a blurred one and a sound", async () => {
  const path = join(mkdtempSync(join(tmpdir(), "lunarsolve-")), "ring.png");
  writeRingPng(path);
  const cell = await runSource(`m = load_image("${path}")\nshow_image(m)\nshow_image(convolve2d(m, blur_kernel(5)))`);
  await cell.scrollIntoViewIfNeeded();
  await takeScreenshot("images");
  const images = cell.locator("canvas.output-image");
  assert.equal(await images.count(), 2);
  assert.equal(await images.first().evaluate((canvas: HTMLCanvasElement) => canvas.width), 64);
  const sharp = await countColorsOfImage(images.first());
  const blurred = await countColorsOfImage(images.last());
  assert.ok(sharp > 20 && blurred > sharp, `sharp ${sharp}, blurred ${blurred}`);

  const square = ["v = []", "for k in 1..400", "  s = 1/2", "  if floor(k / 20) != floor(k / 40) * 2", "    s = -1/2", "  end", "  v = append(v, s)", "end", "play_sound(v, 8000)"];
  const sound = await runSource(square.join("\n"));
  await takeScreenshot("sound");
  const player = sound.locator("audio");
  assert.equal(await player.count(), 1);
  await page.waitForFunction((element) => (element as HTMLAudioElement).duration > 0.04, await player.elementHandle());
});

/** Copies a WebGL canvas into a 2D one to count its colors, and tells the share of dark pixels. */
const readGpuCanvas = (cell: Locator) => cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = canvas.width;
  copy.height = canvas.height;
  const context = copy.getContext("2d")!;
  context.drawImage(canvas, 0, 0);
  const { data } = context.getImageData(0, 0, copy.width, copy.height);
  const pixels = new Uint32Array(data.buffer);
  const dark = pixels.filter((pixel) => (pixel & 0xff) + ((pixel >> 8) & 0xff) + ((pixel >> 16) & 0xff) < 60).length;
  return { colors: new Set(pixels).size, darkShare: dark / pixels.length };
});

test("draws complex plots on the graphics card", async () => {
  await runSource("unknown z, c");
  const domain = await runSource("plot_complex((z^2 - 1)/(z^2 + z + 1), -3, 3)");
  await page.waitForTimeout(500);
  await domain.scrollIntoViewIfNeeded();
  await takeScreenshot("domain_coloring");
  assert.equal(await domain.locator(".plot-message:not([hidden])").count(), 0);
  assert.ok((await readGpuCanvas(domain)).colors > 1000);

  const mandelbrot = await runSource("fractal(z^2 + c)");
  await page.waitForTimeout(500);
  await mandelbrot.scrollIntoViewIfNeeded();
  await takeScreenshot("mandelbrot");
  assert.equal(await mandelbrot.locator(".plot-message:not([hidden])").count(), 0);
  const before = await readGpuCanvas(mandelbrot);
  assert.ok(before.colors > 500);
  // The inside of the set is dark.
  assert.ok(before.darkShare > 0.05 && before.darkShare < 0.6, String(before.darkShare));

  const canvas = mandelbrot.locator("canvas");
  const box = await canvas.boundingBox();
  assert.ok(box);
  await page.mouse.move(box.x + box.width * 0.5, box.y + 190);
  assert.match((await mandelbrot.locator(".plot-tooltip").textContent()) ?? "", /^-?\d+\.\d+ [+−] \d+\.\d+i$/);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.5 + 120, box.y + 190, { steps: 4 });
  await page.mouse.up();
  await mandelbrot.getByRole("button", { name: "Zoom in (or Ctrl + wheel)" }).click();
  await mandelbrot.getByRole("button", { name: "Zoom in (or Ctrl + wheel)" }).click();
  await page.waitForTimeout(300);
  await takeScreenshot("mandelbrot_moved");
  const after = await readGpuCanvas(mandelbrot);
  assert.notEqual(after.darkShare, before.darkShare);

  const julia = await runSource("fractal(z^2 + (-4/5 + 39/250*i), 300)");
  await page.waitForTimeout(500);
  await julia.scrollIntoViewIfNeeded();
  await takeScreenshot("julia");
  assert.ok((await readGpuCanvas(julia)).colors > 500);

  const refused = await runSource("unknown g(z)\nplot_complex(g(z))");
  assert.match((await refused.locator(".error").textContent()) ?? "", /cannot draw g/);
  await refused.getByRole("button", { name: "Remove this cell" }).click();
});

/** A hash of the pixels of a plot, 2D or WebGL. */
const hashCanvas = (cell: Locator) => cell.locator("canvas").evaluate((canvas: HTMLCanvasElement) => {
  const copy = document.createElement("canvas");
  copy.width = canvas.width;
  copy.height = canvas.height;
  const context = copy.getContext("2d")!;
  context.drawImage(canvas, 0, 0);
  const { data } = context.getImageData(0, 0, copy.width, copy.height);
  let hash = 0;
  for (let index = 0; index < data.length; index += 4) hash = (Math.imul(hash, 31) + (data[index]! ^ (data[index + 1]! << 8) ^ (data[index + 2]! << 16))) | 0;
  return hash;
});

/** Pauses the animation of a plot and moves its slider to a part of the time range. */
async function showPlotAtTime(cell: Locator, part: number): Promise<void> {
  if (await cell.getByRole("button", { name: "Pause" }).count()) await cell.getByRole("button", { name: "Pause" }).click();
  await cell.locator(".player input").evaluate((slider: HTMLInputElement, value) => {
    slider.value = String(value);
    slider.dispatchEvent(new Event("input"));
  }, Math.round(part * 1000));
  await page.waitForTimeout(700);
}

test("animates plots with t, and stops them with the cell", async () => {
  await runSource("unknown x, y, z, c, t");
  const animated: [name: string, source: string][] = [
    ["animated_curve", "plot(sin(2x + t), sin(x - t)/2, -5, 5)"],
    ["animated_contour", "plot(x^2 + y^2 == 2 + sin(t), t, 0, 6.28)"],
    ["animated_surface", "plot(sin(x + t)*cos(y), -3, 3)"],
    ["animated_julia", "fractal(z^2 + 0.7885*exp(i*t), 200)"],
    ["animated_domain", "plot_complex(z^2 + exp(i*t), -3, 3)"],
  ];
  for (const [name, source] of animated) {
    const cell = await runSource(source);
    await cell.scrollIntoViewIfNeeded();
    await page.waitForTimeout(500);
    assert.equal(await cell.locator(".plot-message:not([hidden])").count(), 0, source);
    assert.equal(await cell.locator(".player").count(), 1, source);
    // It plays by itself.
    const first = await cell.locator(".player-readout").textContent();
    await page.waitForTimeout(500);
    assert.notEqual(await cell.locator(".player-readout").textContent(), first, `${source} does not advance`);
    await showPlotAtTime(cell, 0.05);
    const start = await hashCanvas(cell);
    await takeScreenshot(`${name}_start`);
    await showPlotAtTime(cell, 0.4);
    assert.notEqual(await hashCanvas(cell), start, `${source} looks the same at two times`);
    await takeScreenshot(`${name}_later`);
    // Paused, the readout stays.
    const paused = await cell.locator(".player-readout").textContent();
    await page.waitForTimeout(300);
    assert.equal(await cell.locator(".player-readout").textContent(), paused);
  }

  // Rerunning the notebook restarts the earlier animations, so start with an empty one.
  await page.getByRole("button", { name: "Remove every cell and forget everything" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
  await runSource("unknown x, t");
  // A still plot has no player, and a removed animation sends no more requests.
  assert.equal(await (await runSource("plot(sin(x))")).locator(".player").count(), 0);
  const running = await runSource("plot(sin(x + t))");
  await page.waitForTimeout(300);
  // The notebook runs again, and the still plot above asks for its points once.
  const readSession = (request: { postDataJSON(): { session: number } }) => request.postDataJSON().session;
  const oldSession = readSession(await page.waitForRequest((request) => request.url().endsWith("/api/sample")));
  const stillPlotSampled = page.waitForResponse((response) => response.url().endsWith("/api/sample") && readSession(response.request()) !== oldSession);
  await running.getByRole("button", { name: "Remove this cell" }).click();
  await page.waitForFunction(() => !document.querySelector(".cell.waiting"));
  await stillPlotSampled;
  await page.waitForTimeout(500);
  let requests = 0;
  const countRequest = (request: { url(): string }) => request.url().endsWith("/api/sample") && requests++;
  page.on("request", countRequest);
  await page.waitForTimeout(700);
  page.off("request", countRequest);
  assert.equal(requests, 0, "the removed plot goes on asking for points");

  const refused = await runSource("plot(sin(x), t, 0, 1)");
  assert.match((await refused.locator(".error").textContent()) ?? "", /nothing to animate/);
  await page.getByRole("button", { name: "Remove every cell and forget everything" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
});

test("draws several formulas, and clears the memory", async () => {
  const curves = await runSource("unknown x\nplot(gelu(x), relu(x), sigmoid(x), -4, 4)");
  await page.waitForTimeout(300);
  await curves.scrollIntoViewIfNeeded();
  await takeScreenshot("activations");
  assert.equal(await curves.locator(".plot-item").count(), 3);
  assert.equal(await curves.locator(".error").count(), 0);

  const cleared = await runSource("a = 5\nclear\na");
  assert.match((await cleared.locator(".error").textContent()) ?? "", /\ba\b/);
  for (const cell of [cleared, curves]) await cell.getByRole("button", { name: "Remove this cell" }).click();
});

test("shows decimals when the approximate button is clicked", async () => {
  assert.equal(await (await runSource("2 + 2")).locator(".formula-approx").count(), 0, "no button on an integer");
  const cell = await runSource("sqrt(2)");
  const count = await cells().count();
  await cell.hover();
  await takeScreenshot("approx_button");
  await cell.locator(".formula-approx").click();
  await page.waitForFunction((expected) => document.querySelectorAll(".cell").length === expected, count + 1);
  const result = cells().last();
  assert.match((await result.locator(".katex-mathml").textContent()) ?? "", /1\.414213562/);
  assert.equal(await result.locator(".formula-approx").count(), 0);
  await takeScreenshot("approx");
});

test("offers to define a missing name", async () => {
  const cell = await runSource("t^2 + t^2");
  await takeScreenshot("missing_name");
  await cell.getByRole("button", { name: "Calculate with t as an unknown" }).click();
  await cell.locator(".katex").waitFor();
  assert.equal(await cell.locator(".error").count(), 0);
});

test("stops a long program", async () => {
  await newInput().fill("while true\nend");
  await newInput().press("Enter");
  await page.getByRole("button", { name: "Stop" }).click();
  await page.waitForFunction(() => [...document.querySelectorAll(".error")].some((error) => error.textContent.startsWith("stopped")));
  const after = await runSource("1/2 + 1/3");
  assert.equal(await after.locator(".katex").count(), 1);
  await cells().filter({ has: page.locator(".error") }).getByRole("button", { name: "Remove this cell" }).click();
});

test("runs everything again when a cell changes", async () => {
  await page.getByRole("button", { name: "Remove every cell and forget everything" }).click();
  await runSource("a = 2");
  const cell = await runSource("a * 10");
  const first = cells().first().locator("textarea");
  await first.fill("a = 5");
  await first.press("Enter");
  await cell.locator(".katex-mathml", { hasText: "50" }).waitFor({ state: "attached" });
  await newInput().focus();
  await newInput().press("ArrowUp");
  assert.equal(await newInput().inputValue(), "a * 10");
  await newInput().fill("");
});

test("keeps the notebook after a reload, and opens files", async () => {
  await page.reload();
  await page.locator(".katex-mathml", { hasText: "50" }).waitFor({ state: "attached" });
  const file = join(mkdtempSync(join(tmpdir(), "lunarsolve-")), "play.math");
  writeFileSync(file, "# a file\nunknown x\n\nfunction f(n)\n  a = n\n\n  return a^2\nend\n\nf(x + 1)\n");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a .math file" }).click();
  await (await chooser).setFiles(file);
  await page.locator(".katex-mathml", { hasText: "(x+1)" }).waitFor({ state: "attached" });
  assert.equal(await page.locator(".error").count(), 0, await page.locator(".error").allTextContents().then(String));
});

test("shows the Samples pane, and every sample runs", async () => {
  const pane = page.locator(".samples-pane");
  await pane.waitFor();
  const width = (await pane.boundingBox())?.width ?? 0;
  assert.ok(width > 360 && width < 440, `the Samples pane is ${width}px wide`);
  assert.equal(await page.locator(".examples").count(), 0);
  await takeScreenshot("samples-pane");
  const buttons = pane.locator("button.sample");
  const count = await buttons.count();
  assert.ok(count >= 40, `${count} samples`);
  const failures: string[] = [];
  const removeEveryCell = async () => {
    await page.getByRole("button", { name: "Remove every cell and forget everything" }).click();
    await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
  };
  for (let index = 0; index < count; index += 1) {
    // Animated plots keep drawing: a full notebook makes every next sample slower.
    if (await cells().count() >= 12) await removeEveryCell();
    const button = buttons.nth(index);
    const title = (await button.locator(".sample-title").textContent()) ?? "";
    const before = await cells().count();
    await button.click();
    // A sample with empty lines opens as several cells.
    await page.waitForFunction((least) => document.querySelectorAll(".cell").length > least && !document.querySelector("button.sample.running"), before);
    const cell = cells().nth(before);
    const errors = await page.locator(".cell").evaluateAll((all, start) =>
      all.slice(start).flatMap((added) => [...added.querySelectorAll(".error")].map((error) => error.textContent ?? "")), before);
    // The last sample shows that clear forgot a.
    if (errors.length > 0 && title !== "Forget everything") failures.push(`${title}: ${errors.join(" ")}`);
    if (/Mandelbrot|Julia set\b|Julia dendrite|Multibrot|Domain|Image|Sound/.test(title)) {
      await cell.scrollIntoViewIfNeeded();
      await takeScreenshot(`sample-${title.replace(/\W+/g, "-").toLowerCase()}`);
    }
  }
  assert.deepEqual(failures, []);
  await takeScreenshot("samples-all-run");
  await removeEveryCell();
});

test("shows a sample at once, and runs it once however many clicks", async () => {
  const button = page.locator("button.sample", { hasText: "Sound: square wave" });
  const before = await cells().count();
  await button.click();
  await button.click();
  await button.click();
  assert.equal(await page.locator(".pending-cell").count(), 1, "the notebook shows the running sample at once");
  assert.ok(await button.evaluate((element) => element.classList.contains("running")));
  await takeScreenshot("sample-running");
  await page.waitForFunction(() => document.querySelectorAll(".pending-cell").length === 0);
  assert.equal(await cells().count(), before + 2, "one cell for the function, one that plays the wave");
  assert.ok(!(await button.evaluate((element) => element.classList.contains("running"))));
  await page.getByRole("button", { name: "Remove every cell and forget everything" }).click();
  await page.waitForFunction(() => document.querySelectorAll(".cell").length === 0);
});

test("filters the samples by title, group or source", async () => {
  const pane = page.locator(".samples-pane");
  const filter = page.getByRole("searchbox", { name: "Filter samples" });
  const shown = pane.locator("button.sample:visible");
  const total = await shown.count();
  await filter.fill("deriv");
  await takeScreenshot("samples-filtered");
  const titles = await shown.locator(".sample-title").allTextContents();
  assert.ok(titles.length > 0 && titles.length < total, titles.join(", "));
  assert.ok(titles.includes("Derivative"), titles.join(", "));
  assert.equal(await pane.locator(".sample-group:visible").count(), new Set(await shown.evaluateAll((buttons) =>
    buttons.map((button) => button.closest("details")?.querySelector("summary")?.textContent))).size);
  await filter.fill("calculus integral");
  assert.deepEqual(await shown.locator(".sample-title").allTextContents(), ["Integral"]);
  await filter.fill("zzz-nothing");
  assert.equal(await shown.count(), 0);
  assert.ok(await pane.locator(".samples-empty").isVisible());
  await filter.press("Escape");
  assert.equal(await shown.count(), total);
  assert.ok(!(await pane.locator(".samples-empty").isVisible()));
});

test("closes the Samples and Docs frames, and the Samples button opens it again", async () => {
  const tab = (title: string) => page.locator(".fr-tab", { hasText: title });
  const topButton = (title: string) => page.locator(".top-bar .button", { hasText: new RegExp(`^${title}$`) });
  assert.equal(await tab("Notebook").locator(".fr-close").count(), 0);
  await tab("Samples").locator(".fr-close").click();
  await tab("Docs").locator(".fr-close").click();
  assert.equal(await page.locator(".fr-frame").count(), 1);
  await takeScreenshot("frames-closed");
  await topButton("Samples").click();
  assert.equal(await page.locator(".fr-frame").count(), 2);
  assert.ok(await page.locator(".samples-pane").isVisible());
  await takeScreenshot("frames-reopened");
});

test("the Docs button links to the docs site", async () => {
  const docsLink = page.locator(".top-bar a.button", { hasText: /^Docs$/ });
  assert.equal(await docsLink.getAttribute("href"), "https://antoinemopa.github.io/lunarsolve/docs/");
  assert.equal(await docsLink.getAttribute("target"), "_blank");
});

test("refuses other web sites", async () => {
  const post = (headers: Record<string, string>) => fetch(`${url}/api/open`, { method: "POST", headers, body: "{}" });
  assert.equal((await post({ "content-type": "text/plain" })).status, 400);
  assert.equal((await post({ "content-type": "application/json" })).status, 200);
});

test("the page logs no errors", () => assert.deepEqual(problems, []));
