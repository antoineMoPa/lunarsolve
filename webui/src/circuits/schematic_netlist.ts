// Turns a SchematicDescription into the Yosys-style netlist that netlistsvg draws.
// Parts to the ground stand upright with a ground symbol under each; the others lie along the signal path.

import type { CircuitPart, CircuitProbe, SchematicDescription } from "../engine/engine_client.ts";

export const GROUND = "gnd";

/** The most probe colors the skin has. Later channels reuse them. */
export const PROBE_COLORS = 4;

export type PortDirection = "input" | "output";

export interface NetlistCell {
  type: string;
  port_directions: Record<string, PortDirection>;
  connections: Record<string, number[]>;
  attributes: Record<string, string>;
}

export interface YosysNetlist {
  modules: Record<string, { ports: Record<string, never>; cells: Record<string, NetlistCell> }>;
}

type TransistorKind = "npn" | "pnp" | "nmos" | "pmos";
type SourceKind = "voltage_source" | "current_source";
type ShapedKind = TransistorKind | SourceKind | "opamp" | "transformer" | "current_probe";

const SKIN_TYPES: Record<Exclude<CircuitPart["kind"], ShapedKind>, [horizontal: string, vertical: string]> = {
  resistor: ["r_h", "r_v"],
  capacitor: ["c_h", "c_v"],
  inductor: ["l_h", "l_v"],
  diode: ["diode_h", "diode_v"],
  led: ["led_h", "led_v"],
  zener: ["zener_h", "zener_v"],
  switch: ["switch_h", "switch_v"],
};

/** The parts whose symbol has a direction: it has a mirrored drawing, named with _r. */
const DIRECTED_KINDS: CircuitPart["kind"][] = ["diode", "led", "zener"];

/** Picks the drawing of a source from its value: a sine wave, a square wave, or a plain battery-like source. */
export function chooseSourceSymbol(part: CircuitPart): string {
  if (part.kind === "current_source") return "i";
  const value = part.value.toLowerCase();
  if (value.startsWith("sine") || value.startsWith("sin ") || value.startsWith("cos")) return "v_sine";
  if (value.startsWith("square") || value.startsWith("pulse")) return "v_square";
  return "v";
}

/** Counts the parts between each node and the nearest source, so parts can point away from the sources. */
export function measureDistancesFromSources(parts: CircuitPart[]): Map<string, number> {
  const distances = new Map<string, number>();
  let frontier: string[] = [];
  // Voltage sources drive the circuit. Current sources count only when there is no voltage source.
  const hasVoltageSource = parts.some((part) => part.kind === "voltage_source");
  for (const part of parts) {
    if (part.kind !== "voltage_source" && (hasVoltageSource || part.kind !== "current_source")) continue;
    for (const node of part.nodes) if (node !== GROUND && !distances.has(node)) {
      distances.set(node, 0);
      frontier.push(node);
    }
  }
  while (frontier.length > 0) {
    const next: string[] = [];
    for (const node of frontier) for (const part of parts) {
      if (!part.nodes.includes(node)) continue;
      for (const other of part.nodes) if (other !== GROUND && !distances.has(other)) {
        distances.set(other, (distances.get(node) ?? 0) + 1);
        next.push(other);
      }
    }
    frontier = next;
  }
  return distances;
}

/** Hands out the integer net ids of netlistsvg: one per node, and a new one for each ground symbol. */
class NetNumbering {
  private readonly ids = new Map<string, number>();
  private nextId = 2;

  findNetId(node: string): number {
    const known = this.ids.get(node);
    if (known !== undefined) return known;
    const id = this.takeNewNetId();
    this.ids.set(node, id);
    return id;
  }

  takeNewNetId(): number {
    return this.nextId++;
  }

  hasNode(node: string): boolean {
    return this.ids.has(node);
  }
}

function buildGroundCell(net: number): NetlistCell {
  return { type: "gnd", port_directions: { A: "input" }, connections: { A: [net] }, attributes: {} };
}

/** Builds the cell of one part, and a ground cell when one of its ends is on the ground. `currentProbe`: the probe a current probe feeds. */
function buildPartCells(
  part: CircuitPart, nets: NetNumbering, distances: Map<string, number>, currentProbe?: CircuitProbe,
): [NetlistCell, NetlistCell | null] {
  const [plus, minus] = part.nodes;
  const touchesGround = part.nodes.includes(GROUND);
  const groundNet = touchesGround ? nets.takeNewNetId() : null;
  const netOf = (node: string): number => (node === GROUND && groundNet !== null ? groundNet : nets.findNetId(node));
  const ground = groundNet === null ? null : buildGroundCell(groundNet);
  const attributes = { value: part.value };

  if (part.kind === "npn" || part.kind === "pnp" || part.kind === "nmos" || part.kind === "pmos") {
    // The emitter of a PNP and the source of a PMOS are on the positive side, so on top.
    const [top, bottom] = part.kind === "pnp" || part.kind === "pmos" ? [minus, plus] : [plus, minus];
    const cell: NetlistCell = {
      type: part.kind,
      port_directions: { T: "input", K: "input", M: "output" },
      connections: { T: [netOf(top)], K: [netOf(part.nodes[2] ?? GROUND)], M: [netOf(bottom)] },
      attributes,
    };
    return [cell, ground];
  }
  if (part.kind === "opamp") {
    const cell: NetlistCell = {
      type: "opamp",
      port_directions: { P: "input", N: "input", O: "output" },
      connections: { P: [netOf(plus)], N: [netOf(minus)], O: [netOf(part.nodes[2] ?? GROUND)] },
      attributes,
    };
    return [cell, ground];
  }
  if (part.kind === "transformer") {
    const cell: NetlistCell = {
      type: "transformer",
      port_directions: { A: "input", B: "output", C: "output", D: "output" },
      connections: {
        A: [netOf(plus)], B: [netOf(minus)], C: [netOf(part.nodes[2] ?? GROUND)], D: [netOf(part.nodes[3] ?? GROUND)],
      },
      attributes,
    };
    return [cell, ground];
  }
  if (part.kind === "voltage_source" || part.kind === "current_source") {
    const cell: NetlistCell = {
      type: chooseSourceSymbol(part),
      port_directions: { "+": "output", "-": "input" },
      connections: { "+": [netOf(plus)], "-": [netOf(minus)] },
      attributes,
    };
    return [cell, ground];
  }
  // A is the end nearer to a source (or the end that is not on the ground).
  const distanceOf = (node: string): number => (node === GROUND ? Infinity : distances.get(node) ?? Infinity);
  const isTurned = distanceOf(minus) < distanceOf(plus);
  const [first, second] = isTurned ? [minus, plus] : [plus, minus];
  if (part.kind === "current_probe") {
    const color = (currentProbe?.channel ?? 0) % PROBE_COLORS;
    const text = currentProbe ? `CH${currentProbe.channel + 1} ${currentProbe.label}` : part.label;
    const cell: NetlistCell = {
      type: `${touchesGround ? "ammeter_v" : "ammeter_h"}_${color}`,
      port_directions: { A: "input", B: "output" },
      connections: { A: [netOf(first)], B: [netOf(second)] },
      attributes: { value: text },
    };
    return [cell, ground];
  }
  const [horizontal, vertical] = SKIN_TYPES[part.kind];
  const mirror = isTurned && DIRECTED_KINDS.includes(part.kind) ? "_r" : "";
  const cell: NetlistCell = {
    type: (touchesGround ? vertical : horizontal) + mirror,
    port_directions: { A: "input", B: "output" },
    connections: { A: [netOf(first)], B: [netOf(second)] },
    attributes,
  };
  return [cell, ground];
}

/** The skin type of a probe flag: one per color. */
export function nameProbeType(channel: number): string {
  return `probe_${channel % PROBE_COLORS}`;
}

/** Writes the texts of the flags of a probe: "CH1 out", or "CH1 R1 +" and "CH1 R1 −" for a probe that is not against the ground. */
export function labelProbeFlags(probe: CircuitProbe): [plus: string, minus: string | null] {
  const name = `CH${probe.channel + 1} ${probe.label}`;
  return probe.minus === GROUND ? [name, null] : [`${name} +`, `${name} ${MINUS_MARK}`];
}

/** Ends the text of the flag on the minus node of a probe. */
export const MINUS_MARK = "−";

/** Tells a probe of current from a probe of voltage. */
export function isCurrentProbe(probe: CircuitProbe): boolean {
  return probe.unit === "A";
}

/** Builds the netlist of a schematic, with a flag on the plus node of each voltage probe, and current probes in their color. */
export function buildSchematicNetlist(schematic: SchematicDescription): YosysNetlist {
  const nets = new NetNumbering();
  const distances = measureDistancesFromSources(schematic.parts);
  const cells: Record<string, NetlistCell> = {};
  let grounds = 0;
  // ELK keeps the order of the cells where it can, so they go from the sources outwards.
  const nearestDistance = (part: CircuitPart): number => Math.min(...part.nodes.map((node) => distances.get(node) ?? Infinity));
  const parts = schematic.parts.map((part, index) => ({ part, index }));
  parts.sort((first, second) => nearestDistance(first.part) - nearestDistance(second.part) || first.index - second.index);
  parts.forEach(({ part, index }) => {
    const currentProbe = schematic.probes.find((probe) => isCurrentProbe(probe) && probe.part === part.label);
    const [cell, ground] = buildPartCells(part, nets, distances, currentProbe);
    cells[part.label || `part${index + 1}`] = cell;
    if (ground) cells[`ground ${++grounds}`] = ground;
  });
  for (const probe of schematic.probes) {
    if (isCurrentProbe(probe)) continue;
    const [plusText, minusText] = labelProbeFlags(probe);
    const flags: [string, string][] = [[probe.plus, plusText]];
    if (minusText) flags.push([probe.minus, minusText]);
    flags.forEach(([node, text], index) => {
      if (node === GROUND || !nets.hasNode(node)) return;
      cells[`probe ${probe.channel + 1}${index === 0 ? "" : " minus"}`] = {
        type: nameProbeType(probe.channel),
        port_directions: { A: "input" },
        connections: { A: [nets.findNetId(node)] },
        attributes: { value: text },
      };
    });
  }
  return { modules: { schematic: { ports: {}, cells } } };
}
