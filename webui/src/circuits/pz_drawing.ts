// Paints pole-zero maps: x for poles and o for zeros, in the s-plane for analog systems and in the
// z-plane, with its unit circle, for digital filters. One square panel per plane.

import type { BodeSystem } from "../engine/engine_client.ts";
import type { BodeTrace } from "./bode_drawing.ts";
import { getChannelColor } from "./scope_drawing.ts";
import { trimNumber } from "./scope_scale.ts";

const SCREEN_COLOR = "#07090b";
const GRID_COLOR = "rgba(200, 210, 225, 0.16)";
const AXIS_COLOR = "rgba(200, 210, 225, 0.4)";
const TEXT_COLOR = "rgba(225, 232, 242, 0.85)";
const FONT = "11px ui-monospace, Menlo, monospace";
const MARK_SIZE = 5;

type Plane = BodeSystem["plane"];

/** A square panel and the half-width it shows around its center, in the units of its plane. */
interface PlanePanel { plane: Plane; x: number; y: number; size: number; reach: number; centerX: number }

function listPlaneRoots(traces: readonly BodeTrace[], plane: Plane): [number, number][] {
  return traces.filter((trace) => trace.system.plane === plane).flatMap((trace) => [...trace.system.zeros, ...trace.system.poles]);
}

/** A round reach that fits every root, with some room: 1.5 for the z-plane unless roots lie further out. */
function pickReach(roots: readonly [number, number][], plane: Plane): number {
  const largest = Math.max(plane === "z" ? 1.2 : 0, ...roots.map(([re, im]) => Math.max(Math.abs(re), Math.abs(im))));
  if (largest === 0) return 1;
  const step = 10 ** Math.floor(Math.log10(largest * 1.25));
  return Math.ceil((largest * 1.25) / step) * step;
}

/** The planes in use, side by side, s first. */
export function measurePlanePanels(width: number, height: number, traces: readonly BodeTrace[]): PlanePanel[] {
  const planes = (["s", "z"] as const).filter((plane) => traces.some((trace) => trace.system.plane === plane));
  const gap = 24;
  const size = Math.min(height - 40, (width - 40 - gap * (planes.length - 1)) / Math.max(planes.length, 1));
  const total = size * planes.length + gap * (planes.length - 1);
  return planes.map((plane, index) => {
    const x = (width - total) / 2 + index * (size + gap);
    const reach = pickReach(listPlaneRoots(traces, plane), plane);
    // The s-plane leans left: stable poles have negative real parts.
    return { plane, x, y: Math.max(24, (height - size) / 2), size, reach, centerX: plane === "s" ? reach * 0.4 : 0 };
  });
}

function placePoint(panel: PlanePanel, re: number, im: number): [number, number] {
  const scale = panel.size / (2 * panel.reach);
  return [panel.x + panel.size / 2 + (re - panel.centerX) * scale, panel.y + panel.size / 2 - im * scale];
}

function drawPlaneGrid(context: CanvasRenderingContext2D, panel: PlanePanel): void {
  context.fillStyle = SCREEN_COLOR;
  context.fillRect(panel.x, panel.y, panel.size, panel.size);
  const step = panel.reach / 4;
  context.lineWidth = 1;
  for (let k = -8; k <= 8; k++) {
    const value = k * step;
    const [x] = placePoint(panel, value, 0);
    const [, y] = placePoint(panel, 0, value);
    context.strokeStyle = k === 0 ? AXIS_COLOR : GRID_COLOR;
    if (x >= panel.x && x <= panel.x + panel.size) {
      context.beginPath(); context.moveTo(x, panel.y); context.lineTo(x, panel.y + panel.size); context.stroke();
    }
    if (y >= panel.y && y <= panel.y + panel.size) {
      context.beginPath(); context.moveTo(panel.x, y); context.lineTo(panel.x + panel.size, y); context.stroke();
    }
  }
  if (panel.plane === "z") {
    const [cx, cy] = placePoint(panel, 0, 0);
    context.strokeStyle = AXIS_COLOR;
    context.setLineDash([4, 4]);
    context.beginPath(); context.arc(cx, cy, panel.size / (2 * panel.reach), 0, Math.PI * 2); context.stroke();
    context.setLineDash([]);
  }
  context.font = FONT;
  context.fillStyle = TEXT_COLOR;
  context.textBaseline = "bottom";
  context.textAlign = "left";
  context.fillText(panel.plane === "s" ? "s-plane (rad/s)" : "z-plane, unit circle", panel.x, panel.y - 6);
  context.textAlign = "right";
  context.fillText(`±${trimNumber(panel.reach, 3)}`, panel.x + panel.size, panel.y - 6);
}

function drawRootMarks(context: CanvasRenderingContext2D, panel: PlanePanel, trace: BodeTrace): void {
  context.save();
  context.beginPath();
  context.rect(panel.x, panel.y, panel.size, panel.size);
  context.clip();
  context.strokeStyle = getChannelColor(trace.index);
  context.lineWidth = 2;
  for (const [re, im] of trace.system.poles) {
    const [x, y] = placePoint(panel, re, im);
    context.beginPath();
    context.moveTo(x - MARK_SIZE, y - MARK_SIZE); context.lineTo(x + MARK_SIZE, y + MARK_SIZE);
    context.moveTo(x + MARK_SIZE, y - MARK_SIZE); context.lineTo(x - MARK_SIZE, y + MARK_SIZE);
    context.stroke();
  }
  for (const [re, im] of trace.system.zeros) {
    const [x, y] = placePoint(panel, re, im);
    context.beginPath(); context.arc(x, y, MARK_SIZE, 0, Math.PI * 2); context.stroke();
  }
  context.restore();
}

/** Paints every plane in use, with the roots of the shown systems. `all` sets the scale, so hiding a system keeps it. */
export function drawPoleZeroMaps(context: CanvasRenderingContext2D, width: number, height: number, all: readonly BodeTrace[], shown: readonly BodeTrace[]): void {
  for (const panel of measurePlanePanels(width, height, all)) {
    drawPlaneGrid(context, panel);
    for (const trace of shown) if (trace.system.plane === panel.plane) drawRootMarks(context, panel, trace);
  }
}
