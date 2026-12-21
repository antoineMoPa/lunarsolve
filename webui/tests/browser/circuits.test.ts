// Circuits, scopes and constellations in Chrome, against a real lunarsolve --web.
// SCREENSHOTS=folder keeps pictures.

import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { chromium, type Browser, type Locator, type Page } from "playwright-core";

import { SAMPLES } from "../../src/samples/sample_list.ts";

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
  page = await browser.newPage({ viewport: { width: 1000, height: 1100 } });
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

async function takeScreenshot(cell: Locator, name: string): Promise<void> {
  await page.waitForTimeout(300);
  if (process.env.SCREENSHOTS) await cell.screenshot({ path: join(process.env.SCREENSHOTS, `${name}.png`) });
}

const readCanvasPicture = (cell: Locator) => cell.locator("canvas.scope-canvas").evaluate((element: HTMLCanvasElement) => element.toDataURL());

const RC = 'rc = schematic(voltage_source("in", "gnd", square(5, 100)), resistor("in", "out", 1e3), capacitor("out", "gnd", 2e-6), probe("in"), probe("out"))';

test("draws a circuit with its probe flags", async () => {
  const cell = await runSource(`${RC}\nrc`);
  const drawing = cell.locator(".schematic svg");
  await drawing.waitFor();
  const text = (await drawing.textContent()) ?? "";
  for (const part of ["R1", "1 kΩ", "C1", "2 µF", "CH1", "CH2"]) assert.ok(text.includes(part), `the schematic shows ${part}`);
  await takeScreenshot(cell, "circuit_schematic");
});

test("draws diodes and transistors", async () => {
  const examples: [name: string, source: string, texts: string[]][] = [
    ["bridge", 'schematic(voltage_source("a", "b", sine(10, 50)), diode("a", "out"), diode("b", "out"), diode(0, "a"), diode(0, "b"), resistor("out", 0, 1e3), probe("out"))', ["D4", "700 mV"]],
    ["zener_led", 'schematic(voltage_source("in", 0, 9), resistor("in", "out", 220), zener(0, "out", 5.1), resistor("out", "a", 330), led("a", 0), led("out", "b"), zener("b", 0, 3), probe("out"))', ["D1", "5.1 V", "2 V"]],
    ["npn_amplifier", 'schematic(voltage_source("vcc", 0, 12), voltage_source("in", 0, sine(0.1, 1e3)), capacitor("in", "b", 1e-6), resistor("vcc", "b", 47e3), resistor("b", 0, 10e3), resistor("vcc", "c", 4.7e3), npn("c", "b", "e"), resistor("e", 0, 1e3), probe("c"))', ["Q1", "gain 100"]],
    ["pnp_switch", 'schematic(voltage_source("vcc", 0, 5), pnp("out", "b", "vcc"), resistor("b", 0, 10e3), resistor("out", 0, 1e3), probe("out"))', ["Q1"]],
    ["cmos", 'schematic(voltage_source("vdd", 0, 5), voltage_source("in", 0, triangle(5, 100)), pmos("out", "in", "vdd"), nmos("out", "in", 0), probe("out"))', ["M1", "M2", "Vt 2 V"]],
  ];
  for (const [name, source, texts] of examples) {
    const cell = await runSource(source);
    const drawing = cell.locator(".schematic svg");
    await drawing.waitFor();
    const text = (await drawing.textContent()) ?? "";
    for (const part of texts) assert.ok(text.includes(part), `${name} shows ${part}`);
    await takeScreenshot(cell, `semiconductors_${name}`);
  }
});

test("draws op-amps, switches, current probes and transformers", async () => {
  const examples: [name: string, source: string, texts: string[]][] = [
    ["opamp", 'schematic(voltage_source("in", 0, 1), opamp("in", "fb", "out", 15), resistor("out", "fb", 9e3), resistor("fb", 0, 1e3), probe("out"))', ["U1", "-15 V to 15 V"]],
    ["switch", 'schematic(capacitor("c", 0, 1e-6, 5), switch("c", "a", 1e-3), current_probe("a", "r"), resistor("r", 0, 1e3), probe("c"))', ["S1", "closes at 1 ms", "1 µF, 5 V", "CH1 I a→r"]],
    ["transformer", 'schematic(voltage_source("in", 0, sine(325, 50)), transformer("in", 0, "s", 0, 20), resistor("s", 0, 100), probe("s"))', ["T1", "20:1"]],
  ];
  for (const [name, source, texts] of examples) {
    const cell = await runSource(source);
    const drawing = cell.locator(".schematic svg");
    await drawing.waitFor();
    const text = (await drawing.textContent()) ?? "";
    for (const part of texts) assert.ok(text.includes(part), `${name} shows ${part}`);
    await takeScreenshot(cell, `parts_${name}`);
  }
});

test("runs every op-amp, switch and transformer sample", async () => {
  for (const sample of SAMPLES.filter((sample) => sample.group === "Op-amps, switches and transformers")) {
    const cell = await runSource(sample.source);
    await cell.locator(".schematic svg, canvas").first().waitFor();
    await takeScreenshot(cell, `sample_${sample.title.replaceAll(" ", "_")}`);
  }
});

test("runs every diode and transistor sample on the scope", async () => {
  for (const sample of SAMPLES.filter((sample) => sample.group === "Diodes and transistors")) {
    const cell = await runSource(sample.source);
    await cell.locator("canvas.scope-canvas").waitFor();
    await cell.locator(".schematic svg").waitFor();
    await takeScreenshot(cell, `sample_${sample.title.replaceAll(" ", "_")}`);
  }
});

test("switches a scope between switch-on and steady state", async () => {
  const cell = await runSource(`${RC}\nscope(rc)`);
  await cell.locator("canvas.scope-canvas").waitFor();
  await page.waitForTimeout(200);
  const switchOn = await readCanvasPicture(cell);
  await cell.getByRole("button", { name: "Steady state" }).click();
  await page.waitForTimeout(200);
  assert.notEqual(await readCanvasPicture(cell), switchOn, "the steady state looks different");
  await takeScreenshot(cell, "circuit_scope_steady");
  await cell.getByRole("button", { name: "XY" }).click();
  await takeScreenshot(cell, "circuit_scope_xy");
});

test("explains why a formula source has no steady state", async () => {
  const cell = await runSource('unknown t\nscope(schematic(voltage_source("a", 0, exp(-t)), resistor("a", 0, 1), probe("a")), 1)');
  const steady = cell.getByRole("button", { name: "Steady state" });
  assert.equal(await steady.isDisabled(), true);
  assert.match((await steady.getAttribute("title")) ?? "", /formula of t/);
});

test("draws a noisy QAM-16 constellation over its ideal points", async () => {
  const cell = await runSource("bits = random_bits(400, 1)\nconstellation(add_noise(qam(bits, 16), 0.2, 2), qam(bits, 16))");
  await cell.locator("canvas.scope-canvas").waitFor();
  assert.equal(await cell.getByRole("button", { name: "Steady state" }).count(), 0, "a constellation has no time");
  await takeScreenshot(cell, "circuit_constellation");
});

test("sends QAM through an RLC channel and reads the text back", async () => {
  const cell = await runSource([
    'bits = text_to_bits("Moon")', "symbols = qam(bits, 16)", "rate = 32000", "wave = modulate(symbols, 32, 4)",
    'channel = schematic(voltage_source("tx", 0, samples(wave, rate)), resistor("tx", "a", 10), inductor("a", "b", 10e-3), capacitor("b", "rx", 158e-9), resistor("rx", 0, 100), probe("tx"), probe("rx"))',
    "scope(channel)",
    "received = demodulate(simulate(channel, length(wave)/rate, rate)[2], 32, 4) * 11/10",
    "constellation(received, symbols)",
    "bits_to_text(qam_bits(received, 16))",
  ].join("\n"));
  await cell.locator(".schematic svg").waitFor();
  assert.equal(await cell.locator("canvas.scope-canvas").count(), 2, "a scope and a constellation");
  assert.match((await cell.textContent()) ?? "", /Moon/);
  await takeScreenshot(cell, "circuit_qam_channel");
});

test("shows an eye diagram", async () => {
  const cell = await runSource("eye(modulate(psk(random_bits(64, 3), 2), 16, 0), 16)");
  await cell.getByRole("button", { name: "Eye" }).click();
  await takeScreenshot(cell, "circuit_eye");
  assert.deepEqual(problems, []);
});

test("draws a Bode plot beside its circuit, and hides a system", async () => {
  const cell = await runSource(`${RC}\nunknown s\nbode(rc, "out", butter(2, 80, 8000))`);
  await cell.locator("canvas.bode-canvas").waitFor();
  assert.equal(await cell.locator(".schematic svg").count(), 1, "the circuit shows beside the plot");
  await page.waitForTimeout(200);
  const both = await readCanvasPicture(cell);
  const canvas = cell.locator("canvas.bode-canvas");
  const box = await canvas.boundingBox();
  assert.ok(box, "the plot has a size");
  await page.mouse.move(box.x + box.width * 0.5, box.y + box.height * 0.3);
  await takeScreenshot(cell, "bode_cursor");
  await page.mouse.move(0, 0);
  await cell.getByRole("button", { name: "Show or hide order 2 filter at 8 kHz" }).click();
  await page.waitForTimeout(200);
  assert.notEqual(await readCanvasPicture(cell), both, "hiding the filter changes the picture");
  assert.deepEqual(problems, []);
});

test("opens pzmap on the poles and zeros, and switches to the Bode plot", async () => {
  const cell = await runSource('unknown s\npzmap((s + 1)/(s^2 + s + 4), butter(4, 1000, 8000))');
  await cell.locator("canvas.bode-canvas").waitFor();
  assert.equal(await cell.getByRole("button", { name: "Poles and zeros" }).getAttribute("aria-pressed"), "true");
  await page.waitForTimeout(200);
  await takeScreenshot(cell, "pzmap");
  const poles = await readCanvasPicture(cell);
  await cell.getByRole("button", { name: "Bode plot" }).click();
  await page.waitForTimeout(200);
  assert.notEqual(await readCanvasPicture(cell), poles, "the Bode plot replaces the map");
  assert.deepEqual(problems, []);
});
