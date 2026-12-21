import assert from "node:assert/strict";
import { test } from "node:test";

import type { SchematicDescription } from "../../src/engine/engine_client.ts";
import { buildSchematicNetlist, chooseSourceSymbol, labelProbeFlags } from "../../src/circuits/schematic_netlist.ts";
import {
  findRisingCrossing, findStepIndexAtLeast, formatPerDivision, formatWithPrefix, nameChannelPair, pickChannelSetting,
  pickChannelSettings, pickSecondsPerDivision, readStepAtIndex, stepScale,
} from "../../src/circuits/scope_scale.ts";

const RC: SchematicDescription = {
  kind: "schematic",
  parts: [
    { kind: "voltage_source", label: "V1", value: "square 5 V 100 Hz", nodes: ["in", "gnd"] },
    { kind: "resistor", label: "R1", value: "1 kΩ", nodes: ["in", "out"] },
    { kind: "capacitor", label: "C1", value: "2 µF", nodes: ["out", "gnd"] },
  ],
  probes: [{ channel: 0, label: "in", plus: "in", minus: "gnd" }, { channel: 1, label: "out", plus: "out", minus: "gnd" }],
};

test("walks the 1-2-5 steps", () => {
  assert.deepEqual([-2, -1, 0, 1, 2, 3, 4].map(readStepAtIndex).map((step) => Number(step.toPrecision(3))), [0.2, 0.5, 1, 2, 5, 10, 20]);
  assert.equal(readStepAtIndex(findStepIndexAtLeast(0.004)), 0.005);
  assert.equal(readStepAtIndex(findStepIndexAtLeast(5)), 5);
  assert.equal(readStepAtIndex(findStepIndexAtLeast(5.01)), 10);
  assert.equal(stepScale(0.005, 1), 0.01);
  assert.equal(stepScale(0.0064, 1), 0.01);
  assert.equal(stepScale(0.0064, -1), 0.005);
});

test("picks volts per division that fill most of the screen", () => {
  const square = pickChannelSetting({ minimum: 0, maximum: 5 });
  assert.equal(readStepAtIndex(square.scaleIndex), 1);
  assert.equal(square.center, 2.5);
  const sine = pickChannelSetting({ minimum: -1, maximum: 1 });
  assert.equal(readStepAtIndex(sine.scaleIndex), 0.5);
  assert.equal(sine.center, 0);
  const lanes = pickChannelSettings([{ minimum: -1, maximum: 1 }, { minimum: -1, maximum: 1 }, { minimum: -1, maximum: 1 }]);
  assert.deepEqual(lanes.map((lane) => Number(lane.lane.toFixed(3))), [2.667, 0, -2.667]);
});

test("picks time per division, exactly when 1-2-5 would leave the screen empty", () => {
  assert.equal(pickSecondsPerDivision(0.05), 0.005);
  assert.equal(pickSecondsPerDivision(0.064), 0.0064);
  assert.equal(pickSecondsPerDivision(0.019), 0.002);
});

test("finds a rising edge for the trigger", () => {
  assert.equal(findRisingCrossing([5, 5, 0, 0, 5, 5]), 4);
  assert.equal(findRisingCrossing([1, 1, 1]), null);
});

test("writes values with SI prefixes", () => {
  assert.equal(formatWithPrefix(0.005, "s"), "5 ms");
  assert.equal(formatWithPrefix(2e-6, "F"), "2 µF");
  assert.equal(formatWithPrefix(-1.5, "V"), "−1.5 V");
  assert.equal(formatPerDivision(0.5, ""), "0.5/div");
  assert.equal(formatPerDivision(2, "V"), "2 V/div");
});

test("names a constellation pair by what its labels share", () => {
  assert.equal(nameChannelPair("received I", "received Q"), "received");
  assert.equal(nameChannelPair("I", "Q"), "I · Q");
});

test("builds a netlist with a ground symbol per ground end and a flag per probe", () => {
  const cells = buildSchematicNetlist(RC).modules.schematic?.cells ?? {};
  const types = Object.values(cells).map((cell) => cell.type).sort();
  assert.deepEqual(types, ["c_v", "gnd", "gnd", "probe_0", "probe_1", "r_h", "v_square"]);
  const resistor = cells.R1;
  const capacitor = cells.C1;
  assert.ok(resistor && capacitor);
  // The resistor starts where the source is, and its end is where the capacitor starts.
  assert.deepEqual(resistor.connections.A, cells.V1?.connections["+"]);
  assert.deepEqual(resistor.connections.B, capacitor.connections.A);
  assert.deepEqual(capacitor.port_directions, { A: "input", B: "output" });
  const grounds = Object.values(cells).filter((cell) => cell.type === "gnd").map((cell) => cell.connections.A?.[0]);
  assert.notEqual(grounds[0], grounds[1]);
  assert.equal(cells["probe 2"]?.attributes.value, "CH2 out");
});

test("points diodes along their current, and puts the positive side of a transistor on top", () => {
  const cells = buildSchematicNetlist({
    kind: "schematic",
    parts: [
      { kind: "voltage_source", label: "V1", value: "5 V", nodes: ["in", "gnd"] },
      { kind: "diode", label: "D1", value: "0.7 V", nodes: ["in", "out"] },
      { kind: "diode", label: "D2", value: "0.7 V", nodes: ["out", "in"] },
      { kind: "zener", label: "D3", value: "5.1 V", nodes: ["gnd", "out"] },
      { kind: "pnp", label: "Q1", value: "gain 100", nodes: ["gnd", "in", "out"] },
    ],
    probes: [],
  }).modules.schematic?.cells ?? {};
  assert.deepEqual(["D1", "D2", "D3", "Q1"].map((label) => cells[label]?.type), ["diode_h", "diode_h_r", "zener_v_r", "pnp"]);
  // A pnp lists its collector, emitter and base.
  assert.deepEqual(cells.Q1?.connections.T, cells.V1?.connections["+"]);
  assert.deepEqual(cells.Q1?.connections.K, cells.D1?.connections.B);
});

test("draws a current probe as an ammeter in its channel color, without a flag", () => {
  const cells = buildSchematicNetlist({
    kind: "schematic",
    parts: [
      { kind: "voltage_source", label: "V1", value: "5 V", nodes: ["in", "gnd"] },
      { kind: "switch", label: "S1", value: "closes at 1 ms", nodes: ["in", "a"] },
      { kind: "current_probe", label: "A1", value: "ammeter", nodes: ["a", "b"] },
      { kind: "opamp", label: "U1", value: "ideal", nodes: ["b", "gnd", "out"] },
      { kind: "transformer", label: "T1", value: "10:1", nodes: ["out", "gnd", "s", "gnd"] },
    ],
    probes: [
      { channel: 0, label: "out", plus: "out", minus: "gnd", unit: "V" },
      { channel: 1, label: "I a→b", plus: "a", minus: "b", unit: "A", part: "A1" },
    ],
  }).modules.schematic?.cells ?? {};
  assert.deepEqual(["S1", "A1", "U1", "T1"].map((label) => cells[label]?.type), ["switch_h", "ammeter_h_1", "opamp", "transformer"]);
  assert.equal(cells.A1?.attributes.value, "CH2 I a→b");
  assert.equal(cells["probe 2"], undefined);
  assert.deepEqual(cells.U1?.connections.O, cells.T1?.connections.A);
});

test("labels a probe that is not against the ground with + and −", () => {
  assert.deepEqual(labelProbeFlags({ channel: 1, label: "R1", plus: "a", minus: "b" }), ["CH2 R1 +", "CH2 R1 −"]);
  assert.equal(chooseSourceSymbol({ kind: "voltage_source", label: "V", value: "sine 5 V 50 Hz", nodes: ["a", "gnd"] }), "v_sine");
  assert.equal(chooseSourceSymbol({ kind: "voltage_source", label: "V", value: "12 V", nodes: ["a", "gnd"] }), "v");
});
