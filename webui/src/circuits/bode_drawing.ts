// Paints a Bode plot on a 2D canvas: gain in dB over phase in degrees, both against frequency on a log axis.

import type { BodeSystem } from "../engine/engine_client.ts";
import { getChannelColor } from "./scope_drawing.ts";
import { formatWithPrefix, trimNumber } from "./scope_scale.ts";

const SCREEN_COLOR = "#07090b";
const GRID_COLOR = "rgba(200, 210, 225, 0.16)";
const MINOR_GRID_COLOR = "rgba(200, 210, 225, 0.06)";
const TEXT_COLOR = "rgba(225, 232, 242, 0.85)";
const DIM_TEXT_COLOR = "rgba(225, 232, 242, 0.5)";
const FONT = "11px ui-monospace, Menlo, monospace";

/** Room for the value labels left of each panel, and the frequency labels under the lower one. */
export const LEFT_MARGIN = 58;
const RIGHT_MARGIN = 14;
const TOP_MARGIN = 10;
const PANEL_GAP = 26;
const BOTTOM_MARGIN = 30;

/** Where a panel sits, in CSS pixels, and the values at its bottom and top edges. */
export interface BodePanel { x: number; y: number; width: number; height: number; low: number; high: number; unit: string; name: string }

/** Both panels, and the frequency range across them, as powers of ten. */
export interface BodeLayout { gain: BodePanel; phase: BodePanel; lowDecade: number; highDecade: number }

/** One system and whether it shows, with its color by position. */
export interface BodeTrace { index: number; system: BodeSystem }

/** Rounds a range out to steps of `step`, with at least one step. */
function roundRangeOut(minimum: number, maximum: number, step: number): [number, number] {
  const low = Math.floor(minimum / step) * step;
  const high = Math.ceil(maximum / step) * step;
  return high > low ? [low, high] : [low - step, high + step];
}

function measureFiniteRange(traces: readonly BodeTrace[], pick: (system: BodeSystem) => readonly (number | null)[]): [number, number] {
  let minimum = Infinity;
  let maximum = -Infinity;
  for (const trace of traces) {
    for (const value of pick(trace.system)) {
      if (value === null || !Number.isFinite(value)) continue;
      minimum = Math.min(minimum, value);
      maximum = Math.max(maximum, value);
    }
  }
  return Number.isFinite(minimum) ? [minimum, maximum] : [-1, 1];
}

/** Splits the canvas into the gain and phase panels, and scales them to the shown systems. */
export function measureBodeLayout(width: number, height: number, traces: readonly BodeTrace[]): BodeLayout {
  const frequencies = traces.flatMap((trace) => trace.system.frequencies).filter((f) => f > 0);
  const lowDecade = Math.floor(Math.log10(Math.min(...frequencies, 1)) + 1e-9);
  const highDecade = Math.ceil(Math.log10(Math.max(...frequencies, 10)) - 1e-9);
  // Very deep notches would squash the rest: the gain axis stops 120 dB under the peak.
  const [gainMinimum, gainMaximum] = measureFiniteRange(traces, (system) => system.magnitude);
  const [gainLow, gainHigh] = roundRangeOut(Math.max(gainMinimum, gainMaximum - 120), gainMaximum, 20);
  const [phaseLow, phaseHigh] = roundRangeOut(...measureFiniteRange(traces, (system) => system.phase), 90);
  const panelWidth = width - LEFT_MARGIN - RIGHT_MARGIN;
  const panelHeight = (height - TOP_MARGIN - PANEL_GAP - BOTTOM_MARGIN) / 2;
  return {
    lowDecade: Math.min(lowDecade, highDecade - 1), highDecade,
    gain: { x: LEFT_MARGIN, y: TOP_MARGIN, width: panelWidth, height: panelHeight, low: gainLow, high: gainHigh, unit: "dB", name: "gain" },
    phase: { x: LEFT_MARGIN, y: TOP_MARGIN + panelHeight + PANEL_GAP, width: panelWidth, height: panelHeight, low: phaseLow, high: phaseHigh, unit: "°", name: "phase" },
  };
}

export function placeFrequency(layout: BodeLayout, frequency: number): number {
  const share = (Math.log10(frequency) - layout.lowDecade) / (layout.highDecade - layout.lowDecade);
  return layout.gain.x + share * layout.gain.width;
}

export function readFrequencyAt(layout: BodeLayout, x: number): number {
  const share = (x - layout.gain.x) / layout.gain.width;
  return 10 ** (layout.lowDecade + share * (layout.highDecade - layout.lowDecade));
}

export function placePanelValue(panel: BodePanel, value: number): number {
  return panel.y + panel.height * (1 - (value - panel.low) / (panel.high - panel.low));
}

/** The value of a system at a frequency, read between its two nearest points. null outside its range. */
export function readSystemAt(system: BodeSystem, values: readonly (number | null)[], frequency: number): number | null {
  const frequencies = system.frequencies;
  if (frequencies.length === 0) return null;
  const first = frequencies[0] ?? 0;
  const last = frequencies[frequencies.length - 1] ?? 0;
  if (frequency < first || frequency > last) return null;
  let index = frequencies.findIndex((f) => f >= frequency);
  if (index <= 0) return values[0] ?? null;
  const before = values[index - 1];
  const after = values[index];
  if (before === null || before === undefined || after === null || after === undefined) return null;
  const f0 = Math.log10(frequencies[index - 1] ?? frequency);
  const f1 = Math.log10(frequencies[index] ?? frequency);
  const share = f1 === f0 ? 0 : (Math.log10(frequency) - f0) / (f1 - f0);
  return before + share * (after - before);
}

/** Picks the step of the value grid: about 4 to 8 lines per panel. */
function pickValueStep(panel: BodePanel): number {
  const span = panel.high - panel.low;
  const steps = panel.unit === "°" ? [15, 30, 45, 90, 180, 360] : [3, 5, 10, 20, 40, 60, 100];
  return steps.find((step) => span / step <= 8) ?? (steps[steps.length - 1] ?? 1);
}

function drawPanelGrid(context: CanvasRenderingContext2D, layout: BodeLayout, panel: BodePanel): void {
  context.fillStyle = SCREEN_COLOR;
  context.fillRect(panel.x, panel.y, panel.width, panel.height);
  context.lineWidth = 1;
  for (let decade = layout.lowDecade; decade < layout.highDecade; decade++) {
    for (let digit = 2; digit <= 9; digit++) {
      const x = Math.round(placeFrequency(layout, digit * 10 ** decade)) + 0.5;
      context.strokeStyle = MINOR_GRID_COLOR;
      context.beginPath(); context.moveTo(x, panel.y); context.lineTo(x, panel.y + panel.height); context.stroke();
    }
  }
  context.strokeStyle = GRID_COLOR;
  for (let decade = layout.lowDecade; decade <= layout.highDecade; decade++) {
    const x = Math.round(placeFrequency(layout, 10 ** decade)) + 0.5;
    context.beginPath(); context.moveTo(x, panel.y); context.lineTo(x, panel.y + panel.height); context.stroke();
  }
  const step = pickValueStep(panel);
  context.font = FONT;
  context.textAlign = "right";
  context.textBaseline = "middle";
  for (let value = Math.ceil(panel.low / step) * step; value <= panel.high + 1e-9; value += step) {
    const y = Math.round(placePanelValue(panel, value)) + 0.5;
    context.strokeStyle = value === 0 ? "rgba(200, 210, 225, 0.34)" : GRID_COLOR;
    context.beginPath(); context.moveTo(panel.x, y); context.lineTo(panel.x + panel.width, y); context.stroke();
    context.fillStyle = TEXT_COLOR;
    context.fillText(`${trimNumber(value, 4)} ${panel.unit}`, panel.x - 6, y);
  }
}

function drawFrequencyLabels(context: CanvasRenderingContext2D, layout: BodeLayout): void {
  const panel = layout.phase;
  context.font = FONT;
  context.fillStyle = TEXT_COLOR;
  context.textAlign = "center";
  context.textBaseline = "top";
  for (let decade = layout.lowDecade; decade <= layout.highDecade; decade++) {
    context.fillText(formatWithPrefix(10 ** decade, "Hz"), placeFrequency(layout, 10 ** decade), panel.y + panel.height + 6);
  }
}

function drawSystemCurve(context: CanvasRenderingContext2D, layout: BodeLayout, panel: BodePanel, trace: BodeTrace, values: readonly (number | null)[]): void {
  context.save();
  context.beginPath();
  context.rect(panel.x, panel.y, panel.width, panel.height);
  context.clip();
  context.strokeStyle = getChannelColor(trace.index);
  context.lineWidth = 1.8;
  context.beginPath();
  let drawing = false;
  trace.system.frequencies.forEach((frequency, index) => {
    const value = values[index];
    if (value === null || value === undefined || !Number.isFinite(value) || frequency <= 0) {
      drawing = false;
      return;
    }
    const x = placeFrequency(layout, frequency);
    const y = placePanelValue(panel, Math.max(value, panel.low - 1000));
    if (drawing) context.lineTo(x, y);
    else context.moveTo(x, y);
    drawing = true;
  });
  context.stroke();
  context.restore();
}

/** Dashed lines at the poles and zeros of each system, labeled in the gain panel. */
function drawCorners(context: CanvasRenderingContext2D, layout: BodeLayout, trace: BodeTrace): void {
  context.save();
  context.setLineDash([3, 4]);
  context.strokeStyle = getChannelColor(trace.index);
  context.globalAlpha = 0.55;
  context.font = FONT;
  context.textAlign = "left";
  context.textBaseline = "top";
  for (const corner of trace.system.corners) {
    const x = Math.round(placeFrequency(layout, corner)) + 0.5;
    if (x < layout.gain.x || x > layout.gain.x + layout.gain.width) continue;
    for (const panel of [layout.gain, layout.phase]) {
      context.beginPath(); context.moveTo(x, panel.y); context.lineTo(x, panel.y + panel.height); context.stroke();
    }
    context.fillStyle = getChannelColor(trace.index);
    context.fillText(formatWithPrefix(corner, "Hz"), x + 4, layout.gain.y + 4 + trace.index * 13);
  }
  context.restore();
}

/** Paints the whole picture. */
export function drawBode(context: CanvasRenderingContext2D, layout: BodeLayout, traces: readonly BodeTrace[]): void {
  for (const panel of [layout.gain, layout.phase]) drawPanelGrid(context, layout, panel);
  drawFrequencyLabels(context, layout);
  for (const trace of traces) drawCorners(context, layout, trace);
  for (const trace of traces) {
    drawSystemCurve(context, layout, layout.gain, trace, trace.system.magnitude);
    drawSystemCurve(context, layout, layout.phase, trace, trace.system.phase);
  }
}

/** A vertical line at the pointer, and the gain and phase of each system there. */
export function drawBodeCursor(context: CanvasRenderingContext2D, layout: BodeLayout, traces: readonly BodeTrace[], x: number): void {
  const frequency = readFrequencyAt(layout, x);
  context.save();
  context.strokeStyle = "rgba(255, 255, 255, 0.5)";
  context.lineWidth = 1;
  for (const panel of [layout.gain, layout.phase]) {
    context.beginPath(); context.moveTo(Math.round(x) + 0.5, panel.y); context.lineTo(Math.round(x) + 0.5, panel.y + panel.height); context.stroke();
  }
  const lines = [{ text: formatWithPrefix(frequency, "Hz", 4), color: DIM_TEXT_COLOR }];
  for (const trace of traces) {
    const gain = readSystemAt(trace.system, trace.system.magnitude, frequency);
    const phase = readSystemAt(trace.system, trace.system.phase, frequency);
    if (gain === null || phase === null) continue;
    lines.push({ text: `${trimNumber(gain, 4)} dB  ${trimNumber(phase, 4)}°`, color: getChannelColor(trace.index) });
    for (const [panel, value] of [[layout.gain, gain], [layout.phase, phase]] as const) {
      if (value < panel.low || value > panel.high) continue;
      context.fillStyle = getChannelColor(trace.index);
      context.beginPath(); context.arc(x, placePanelValue(panel, value), 3.5, 0, Math.PI * 2); context.fill();
    }
  }
  context.font = FONT;
  const boxWidth = Math.max(...lines.map((line) => context.measureText(line.text).width)) + 16;
  const boxX = x + boxWidth + 12 > layout.gain.x + layout.gain.width ? x - boxWidth - 8 : x + 8;
  const boxY = layout.phase.y - PANEL_GAP / 2 - (lines.length * 14 + 8) / 2;
  context.fillStyle = "rgba(14, 17, 22, 0.9)";
  context.fillRect(boxX, boxY, boxWidth, lines.length * 14 + 8);
  context.textAlign = "left";
  context.textBaseline = "top";
  lines.forEach((line, index) => {
    context.fillStyle = line.color;
    context.fillText(line.text, boxX + 8, boxY + 4 + index * 14);
  });
  context.restore();
}
