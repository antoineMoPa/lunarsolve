// Draws a circuit with netlistsvg (ELK lays it out) and our skin, then marks the probes in their channel colors.

import { createElement } from "../shared/dom_helpers.ts";
import type { CircuitPart, SchematicDescription } from "../engine/engine_client.ts";
import { trackDrawingWork } from "../assistant/drawing_frames.ts";
import { buildSchematicNetlist, MINUS_MARK } from "./schematic_netlist.ts";
import skin from "./schematic_skin.svg";

const SVG_NAMESPACE = "http://www.w3.org/2000/svg";
/** Room around the drawing, in SVG units. */
const MARGIN = 10;
/** Room on each side of the text of a probe flag. */
const FLAG_PADDING = 6;
/** Where the stem of a probe flag touches its node, in the flag's own units (see the skin). */
const PROBE_FOOT = { x: 10, y: 30 };

/** Loads netlistsvg only when a schematic is shown: it carries ELK, which is large. */
async function loadNetlistRenderer(): Promise<typeof import("netlistsvg/built/index.js")> {
  const module = await import("netlistsvg/built/index.js");
  // In the static site netlistsvg is a file of its own, where esbuild puts all its exports under default.
  return module.default ?? module;
}

/** Waits until the element is in the page, since SVG text has no size before. */
function waitUntilConnected(element: Element): Promise<void> {
  return new Promise((resolve) => {
    const check = (): void => {
      if (element.isConnected) resolve();
      else requestAnimationFrame(check);
    };
    check();
  });
}

/** Turns the SVG text into a node, without the global style and ids that would clash on a page with several schematics. */
function parseSchematicSvg(text: string): SVGSVGElement {
  const parsed = new DOMParser().parseFromString(text, "image/svg+xml").documentElement;
  const svg = document.importNode(parsed, true) as unknown as SVGSVGElement;
  svg.querySelectorAll("style").forEach((style) => style.remove());
  svg.querySelectorAll("[id]").forEach((element) => element.removeAttribute("id"));
  svg.removeAttribute("width");
  svg.removeAttribute("height");
  svg.setAttribute("class", "schematic-svg");
  // Wire junctions come as circles painted black inline.
  svg.querySelectorAll("circle[style]").forEach((junction) => {
    junction.removeAttribute("style");
    junction.classList.add("junction");
  });
  return svg;
}

interface Point { x: number; y: number }

/** Reads the translate(x,y) of a cell group. */
function readCellOrigin(group: Element): Point | null {
  const match = /translate\(\s*([-\d.]+)[ ,]+([-\d.]+)\s*\)/.exec(group.getAttribute("transform") ?? "");
  return match ? { x: Number(match[1]), y: Number(match[2]) } : null;
}

function readLineEnds(line: SVGLineElement): [Point, Point] {
  const read = (name: string): number => Number(line.getAttribute(name));
  return [{ x: read("x1"), y: read("y1") }, { x: read("x2"), y: read("y2") }];
}

/** Tells whether a point is on a horizontal or vertical wire, ends included. */
function isPointOnLine(point: Point, [start, end]: [Point, Point]): boolean {
  const tolerance = 0.5;
  const isBetween = (value: number, first: number, second: number): boolean =>
    value >= Math.min(first, second) - tolerance && value <= Math.max(first, second) + tolerance;
  if (Math.abs(start.x - end.x) <= tolerance) return Math.abs(point.x - start.x) <= tolerance && isBetween(point.y, start.y, end.y);
  if (Math.abs(start.y - end.y) <= tolerance) return Math.abs(point.y - start.y) <= tolerance && isBetween(point.x, start.x, end.x);
  return false;
}

/**
 * Finds the wires joined to a point: the ones it is on, then the ones their ends are on, and so on.
 * netlistsvg gives one node's wires several names, so the drawing itself tells which wires make a node.
 */
function findConnectedLines(lines: SVGLineElement[], start: Point): SVGLineElement[] {
  const ends = lines.map(readLineEnds);
  const found = new Set<number>();
  const points: Point[] = [start];
  while (points.length > 0) {
    const point = points.pop();
    if (!point) break;
    ends.forEach((line, index) => {
      if (found.has(index) || !isPointOnLine(point, line)) return;
      found.add(index);
      points.push(...line);
    });
  }
  return [...found].flatMap((index) => lines[index] ?? []);
}

/** Colors the wires of each probed node in its channel color, from the foot of its flag. Minus flags leave their wires alone. */
function colorProbedWires(svg: SVGSVGElement): void {
  const lines = [...svg.querySelectorAll("line")];
  const junctions = [...svg.querySelectorAll<SVGCircleElement>("circle.junction")];
  svg.querySelectorAll("rect.probe-flag").forEach((flag) => {
    const group = flag.parentElement;
    const origin = group && readCellOrigin(group);
    const channelClass = [...flag.classList].find((name) => name.startsWith("probe-ch"));
    if (!group || !origin || !channelClass || group.textContent?.trim().endsWith(MINUS_MARK)) return;
    const wires = findConnectedLines(lines, { x: origin.x + PROBE_FOOT.x, y: origin.y + PROBE_FOOT.y });
    for (const wire of wires) {
      if (wire.classList.contains("probe-wire")) continue;
      wire.classList.add("probe-wire", channelClass);
      const wireEnds = readLineEnds(wire);
      for (const junction of junctions) {
        const center = { x: Number(junction.getAttribute("cx")), y: Number(junction.getAttribute("cy")) };
        if (!junction.classList.contains("probe-wire") && isPointOnLine(center, wireEnds)) junction.classList.add("probe-wire", channelClass);
      }
    }
  });
}

/** Fits each probe flag to its text. */
function fitProbeFlags(svg: SVGSVGElement): void {
  svg.querySelectorAll<SVGRectElement>("rect.probe-flag").forEach((flag) => {
    const text = flag.parentNode?.querySelector<SVGTextElement>("text.probe-text");
    if (text) flag.setAttribute("width", String(Math.ceil(text.getComputedTextLength() + 2 * FLAG_PADDING)));
  });
}

/** Sizes the SVG to what was drawn, labels included, which netlistsvg leaves out of its size. */
function fitSchematicSize(svg: SVGSVGElement): void {
  const box = svg.getBBox();
  const width = Math.ceil(box.width + 2 * MARGIN);
  const height = Math.ceil(box.height + 2 * MARGIN);
  svg.setAttribute("viewBox", `${Math.floor(box.x - MARGIN)} ${Math.floor(box.y - MARGIN)} ${width} ${height}`);
  svg.setAttribute("width", String(width));
  svg.setAttribute("height", String(height));
}

/** Lists the parts as text, when the drawing fails. */
function describeParts(parts: CircuitPart[]): string {
  return parts.map((part) => `${part.label} ${part.value} (${part.nodes.join(" – ")})`).join("\n");
}

/** A schematic, drawn as soon as netlistsvg has laid it out. */
export function createSchematicView(schematic: SchematicDescription): HTMLElement {
  const element = createElement("div", { class: "schematic", role: "img", "aria-label": `circuit: ${describeParts(schematic.parts)}` });
  const placeholder = createElement("div", { class: "schematic-note" }, "Drawing the circuit…");
  element.append(placeholder);
  void trackDrawingWork(drawSchematic(schematic, element, placeholder));
  return element;
}

async function drawSchematic(schematic: SchematicDescription, element: HTMLElement, placeholder: HTMLElement): Promise<void> {
  try {
    const netlist = buildSchematicNetlist(schematic);
    const { render } = await loadNetlistRenderer();
    const svg = parseSchematicSvg(await render(skin, netlist));
    if (svg.namespaceURI !== SVG_NAMESPACE) throw new Error("netlistsvg did not return an SVG");
    colorProbedWires(svg);
    placeholder.replaceWith(svg);
    await waitUntilConnected(svg);
    fitProbeFlags(svg);
    fitSchematicSize(svg);
  } catch (error) {
    placeholder.className = "schematic-note schematic-parts";
    placeholder.textContent = describeParts(schematic.parts);
    console.error("Could not draw the circuit", error);
  }
}
