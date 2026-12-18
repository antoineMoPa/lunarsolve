// Paints the scope screen on a 2D canvas: graticule, traces, markers and the cursor readout.

import type { ScopeChannel, ScopeRun } from "../engine/engine_client.ts";
import { DIVISIONS_ACROSS, DIVISIONS_UP, formatWithPrefix, readStepAtIndex, type ChannelSetting } from "./scope_scale.ts";

/** Channel colors of real scopes: yellow, cyan, magenta, green. */
export const CHANNEL_COLORS = ["#f7d722", "#2ed3f2", "#f25ad6", "#4fdc62"] as const;

export function getChannelColor(channel: number): string {
  return CHANNEL_COLORS[channel % CHANNEL_COLORS.length] ?? CHANNEL_COLORS[0];
}

const SCREEN_COLOR = "#07090b";
const GRID_COLOR = "rgba(200, 210, 225, 0.16)";
const AXIS_COLOR = "rgba(200, 210, 225, 0.34)";
const TEXT_COLOR = "rgba(225, 232, 242, 0.85)";
const FONT = "11px ui-monospace, Menlo, monospace";
const MINOR_TICKS = 5;
/** The width of a ground arrow, and the room kept left of the screen for each one. */
const MARKER_WIDTH = 17;

/** The screen area, in CSS pixels, and its number of divisions. */
export interface ScreenBox { x: number; y: number; width: number; height: number; columns: number; rows: number }

/** Everything the drawing needs to know about one channel. */
export interface ChannelTrace { index: number; channel: ScopeChannel; setting: ChannelSetting; values: readonly number[] }

/** The time window of a YT picture. */
export interface TimeWindow { start: number; secondsPerDivision: number }

/** Gives the y of a value of a channel, in CSS pixels. */
export function placeValue(box: ScreenBox, setting: ChannelSetting, value: number): number {
  const divisionHeight = box.height / box.rows;
  const divisions = (value - setting.center) / readStepAtIndex(setting.scaleIndex) + setting.lane;
  return box.y + box.height / 2 - divisions * divisionHeight;
}

/** Gives the value of a channel at a y, the reverse of placeValue. */
export function readValueAt(box: ScreenBox, setting: ChannelSetting, y: number): number {
  const divisions = (box.y + box.height / 2 - y) / (box.height / box.rows);
  return (divisions - setting.lane) * readStepAtIndex(setting.scaleIndex) + setting.center;
}

export function placeTime(box: ScreenBox, window: TimeWindow, time: number): number {
  return box.x + ((time - window.start) / (window.secondsPerDivision * box.columns)) * box.width;
}

export function readTimeAt(box: ScreenBox, window: TimeWindow, x: number): number {
  return window.start + ((x - box.x) / box.width) * window.secondsPerDivision * box.columns;
}

export function drawScreenBackground(context: CanvasRenderingContext2D, width: number, height: number): void {
  context.fillStyle = SCREEN_COLOR;
  context.fillRect(0, 0, width, height);
}

/** Draws the divisions, the center cross with minor ticks, and a faint dotted line between divisions. */
export function drawGraticule(context: CanvasRenderingContext2D, box: ScreenBox): void {
  const columnWidth = box.width / box.columns;
  const rowHeight = box.height / box.rows;
  const centerX = box.x + box.width / 2;
  const centerY = box.y + box.height / 2;
  context.save();
  context.lineWidth = 1;
  context.strokeStyle = GRID_COLOR;
  context.setLineDash([1, 3]);
  context.beginPath();
  for (let column = 1; column < box.columns; column++) {
    const x = Math.round(box.x + column * columnWidth) + 0.5;
    context.moveTo(x, box.y);
    context.lineTo(x, box.y + box.height);
  }
  for (let row = 1; row < box.rows; row++) {
    const y = Math.round(box.y + row * rowHeight) + 0.5;
    context.moveTo(box.x, y);
    context.lineTo(box.x + box.width, y);
  }
  context.stroke();
  context.setLineDash([]);
  context.strokeStyle = AXIS_COLOR;
  context.beginPath();
  context.rect(Math.round(box.x) + 0.5, Math.round(box.y) + 0.5, Math.round(box.width) - 1, Math.round(box.height) - 1);
  const crossX = Math.round(centerX) + 0.5;
  const crossY = Math.round(centerY) + 0.5;
  context.moveTo(crossX, box.y);
  context.lineTo(crossX, box.y + box.height);
  context.moveTo(box.x, crossY);
  context.lineTo(box.x + box.width, crossY);
  // Minor ticks on the center cross and along the edges, five per division.
  const tick = 3;
  for (let step = 1; step < box.columns * MINOR_TICKS; step++) {
    const x = Math.round(box.x + (step * columnWidth) / MINOR_TICKS) + 0.5;
    context.moveTo(x, crossY - tick);
    context.lineTo(x, crossY + tick);
    context.moveTo(x, box.y);
    context.lineTo(x, box.y + tick);
    context.moveTo(x, box.y + box.height - tick);
    context.lineTo(x, box.y + box.height);
  }
  for (let step = 1; step < box.rows * MINOR_TICKS; step++) {
    const y = Math.round(box.y + (step * rowHeight) / MINOR_TICKS) + 0.5;
    context.moveTo(crossX - tick, y);
    context.lineTo(crossX + tick, y);
    context.moveTo(box.x, y);
    context.lineTo(box.x + tick, y);
    context.moveTo(box.x + box.width - tick, y);
    context.lineTo(box.x + box.width, y);
  }
  context.stroke();
  context.restore();
}

/** Sets the glow of a phosphor trace. */
function setTraceStyle(context: CanvasRenderingContext2D, color: string, lineWidth: number): void {
  context.strokeStyle = color;
  context.fillStyle = color;
  context.lineWidth = lineWidth;
  context.lineJoin = "round";
  context.shadowColor = color;
  context.shadowBlur = 5;
}

/** Draws a trace against time, only the samples in the window. A sample that is not a number breaks the line. */
export function drawTimeTrace(context: CanvasRenderingContext2D, box: ScreenBox, window: TimeWindow, run: ScopeRun, trace: ChannelTrace): void {
  const values = trace.values;
  const secondsPerPixel = (window.secondsPerDivision * box.columns) / box.width;
  const first = Math.max(0, Math.floor((window.start - run.start) / run.step) - 1);
  const last = Math.min(values.length - 1, Math.ceil((window.start + secondsPerPixel * box.width - run.start) / run.step) + 1);
  context.save();
  context.beginPath();
  context.rect(box.x, box.y, box.width, box.height);
  context.clip();
  setTraceStyle(context, getChannelColor(trace.index), 1.6);
  context.beginPath();
  let isDrawing = false;
  for (let index = first; index <= last; index++) {
    const value = values[index] ?? NaN;
    if (!Number.isFinite(value)) {
      isDrawing = false;
      continue;
    }
    const x = placeTime(box, window, run.start + index * run.step);
    const y = placeValue(box, trace.setting, value);
    if (isDrawing) context.lineTo(x, y);
    else context.moveTo(x, y);
    isDrawing = true;
  }
  context.stroke();
  context.restore();
}

/**
 * Draws an eye diagram: the trace cut in pieces of two symbols, laid on top of each other.
 * The cuts fall half a symbol before a symbol edge, so the eye opens in the middle of the screen.
 */
export function drawEyeTrace(context: CanvasRenderingContext2D, box: ScreenBox, run: ScopeRun, trace: ChannelTrace, symbolStep: number): void {
  const window: TimeWindow = { start: 0, secondsPerDivision: (2 * symbolStep) / box.columns };
  const span = 2 * symbolStep;
  const shift = symbolStep / 2;
  context.save();
  context.beginPath();
  context.rect(box.x, box.y, box.width, box.height);
  context.clip();
  context.globalCompositeOperation = "lighter";
  context.globalAlpha = 0.32;
  setTraceStyle(context, getChannelColor(trace.index), 1.2);
  context.shadowBlur = 3;
  context.beginPath();
  let previousPiece = -1;
  trace.values.forEach((value, index) => {
    if (!Number.isFinite(value)) return;
    const time = run.start + index * run.step - shift;
    const piece = Math.floor(time / span);
    const x = placeTime(box, window, time - piece * span);
    const y = placeValue(box, trace.setting, value);
    if (piece === previousPiece) {
      context.lineTo(x, y);
    } else {
      // Ends the previous piece at the right edge, where this sample would be on its screen.
      if (piece === previousPiece + 1) context.lineTo(placeTime(box, window, time - previousPiece * span), y);
      context.moveTo(x, y);
    }
    previousPiece = piece;
  });
  context.stroke();
  context.restore();
}

/** How an xy pair is drawn: a line, dots (received symbols), or rings (ideal symbols, over the dots). */
export type XyStyle = "line" | "dots" | "rings";

/** Draws one channel against another, as a line, or as dots or rings for a constellation. */
export function drawXyTrace(context: CanvasRenderingContext2D, box: ScreenBox, horizontal: ChannelTrace, vertical: ChannelTrace, style: XyStyle): void {
  const asDots = style !== "line";
  const radius = style === "rings" ? 4.5 : 2.2;
  const divisionWidth = box.width / box.columns;
  const step = readStepAtIndex(horizontal.setting.scaleIndex);
  const placeX = (value: number): number => box.x + box.width / 2 + ((value - horizontal.setting.center) / step) * divisionWidth;
  const color = getChannelColor(asDots ? horizontal.index : vertical.index);
  const count = Math.min(horizontal.values.length, vertical.values.length);
  context.save();
  context.beginPath();
  context.rect(box.x, box.y, box.width, box.height);
  context.clip();
  setTraceStyle(context, color, 1.4);
  context.beginPath();
  for (let index = 0; index < count; index++) {
    const x = placeX(horizontal.values[index] ?? NaN);
    const y = placeValue(box, vertical.setting, vertical.values[index] ?? NaN);
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
    if (asDots) {
      context.moveTo(x + radius, y);
      context.arc(x, y, radius, 0, 2 * Math.PI);
    } else if (index === 0) {
      context.moveTo(x, y);
    } else {
      context.lineTo(x, y);
    }
  }
  if (style === "rings") {
    context.lineWidth = 1.6;
    context.stroke();
  } else if (asDots) {
    context.globalAlpha = 0.8;
    context.fill();
  } else {
    context.stroke();
  }
  context.restore();
}

/** Draws the arrow at the left edge that marks where 0 is for a channel, with its number, moved left past `overlaps` other arrows. */
export function drawGroundMarker(context: CanvasRenderingContext2D, box: ScreenBox, trace: ChannelTrace, overlaps: number): void {
  const y = placeValue(box, trace.setting, 0);
  const shift = overlaps * MARKER_WIDTH;
  const clamped = Math.min(box.y + box.height - 6, Math.max(box.y + 6, y));
  const isOutside = clamped !== y;
  context.save();
  context.fillStyle = getChannelColor(trace.index);
  context.beginPath();
  context.moveTo(box.x - shift - 16, clamped - 6);
  context.lineTo(box.x - shift - 6, clamped - 6);
  context.lineTo(box.x - shift, clamped);
  context.lineTo(box.x - shift - 6, clamped + 6);
  context.lineTo(box.x - shift - 16, clamped + 6);
  context.closePath();
  if (isOutside) context.globalAlpha = 0.5;
  context.fill();
  context.fillStyle = SCREEN_COLOR;
  context.font = "bold 10px ui-monospace, Menlo, monospace";
  context.textAlign = "center";
  context.textBaseline = "middle";
  context.fillText(String(trace.index + 1), box.x - shift - 9, clamped + 0.5);
  context.restore();
}

/** Draws the trigger marks: a T at the top where the trigger happens, and an arrow at the right at its level. */
export function drawTriggerMarker(context: CanvasRenderingContext2D, box: ScreenBox, x: number, y: number, color: string): void {
  context.save();
  context.fillStyle = color;
  context.strokeStyle = color;
  context.beginPath();
  context.moveTo(x - 5, box.y - 9);
  context.lineTo(x + 5, box.y - 9);
  context.lineTo(x, box.y - 2);
  context.closePath();
  context.fill();
  if (y >= box.y && y <= box.y + box.height) {
    context.beginPath();
    context.moveTo(box.x + box.width + 1, y);
    context.lineTo(box.x + box.width + 9, y - 5);
    context.lineTo(box.x + box.width + 9, y + 5);
    context.closePath();
    context.fill();
  }
  context.restore();
}

/** Writes lines of text in a dark box at the top left of the screen, colored per line. */
export function drawReadoutBox(context: CanvasRenderingContext2D, box: ScreenBox, lines: [text: string, color: string][]): void {
  if (lines.length === 0) return;
  context.save();
  context.font = FONT;
  const width = Math.max(...lines.map(([text]) => context.measureText(text).width)) + 12;
  const height = lines.length * 15 + 7;
  context.fillStyle = "rgba(7, 9, 11, 0.82)";
  context.fillRect(box.x + 4, box.y + 4, width, height);
  context.textBaseline = "top";
  lines.forEach(([text, color], index) => {
    context.fillStyle = color;
    context.fillText(text, box.x + 10, box.y + 8 + index * 15);
  });
  context.restore();
}

/** Draws the vertical cursor line of the hover readout. */
export function drawCursorLine(context: CanvasRenderingContext2D, box: ScreenBox, x: number): void {
  context.save();
  context.strokeStyle = "rgba(255, 255, 255, 0.45)";
  context.setLineDash([4, 3]);
  context.beginPath();
  context.moveTo(Math.round(x) + 0.5, box.y);
  context.lineTo(Math.round(x) + 0.5, box.y + box.height);
  context.stroke();
  context.restore();
}

/** Draws the cross of an xy cursor. */
export function drawCursorCross(context: CanvasRenderingContext2D, box: ScreenBox, x: number, y: number): void {
  context.save();
  context.strokeStyle = "rgba(255, 255, 255, 0.4)";
  context.setLineDash([4, 3]);
  context.beginPath();
  context.moveTo(Math.round(x) + 0.5, box.y);
  context.lineTo(Math.round(x) + 0.5, box.y + box.height);
  context.moveTo(box.x, Math.round(y) + 0.5);
  context.lineTo(box.x + box.width, Math.round(y) + 0.5);
  context.stroke();
  context.restore();
}

/** Labels the axes of an xy picture, like I and Q for a constellation, with the value of the edge divisions. */
export function drawAxisNames(context: CanvasRenderingContext2D, box: ScreenBox, horizontal: ChannelTrace, vertical: ChannelTrace): void {
  context.save();
  context.font = FONT;
  context.fillStyle = TEXT_COLOR;
  const stepX = readStepAtIndex(horizontal.setting.scaleIndex);
  const stepY = readStepAtIndex(vertical.setting.scaleIndex);
  const halfColumns = box.columns / 2;
  const halfRows = box.rows / 2;
  context.textBaseline = "bottom";
  context.textAlign = "right";
  context.fillText(horizontal.channel.label || "x", box.x + box.width - 6, box.y + box.height / 2 - 4);
  context.textAlign = "left";
  context.textBaseline = "top";
  context.fillText(vertical.channel.label || "y", box.x + box.width / 2 + 6, box.y + 5);
  context.fillStyle = "rgba(225, 232, 242, 0.5)";
  context.textBaseline = "top";
  context.textAlign = "right";
  const right = horizontal.setting.center + halfColumns * stepX;
  context.fillText(formatWithPrefix(right, horizontal.channel.unit), box.x + box.width - 6, box.y + box.height / 2 + 6);
  context.textAlign = "left";
  const top = vertical.setting.center + (halfRows - vertical.setting.lane) * stepY;
  context.textBaseline = "top";
  context.fillText(formatWithPrefix(top, vertical.channel.unit), box.x + box.width / 2 + 6, box.y + 20);
  context.restore();
}

/** Builds the screen box of a canvas: a square for dots, otherwise ten divisions by eight, with room for the ground arrows. */
export function measureScreenBox(width: number, height: number, isSquare: boolean, channels: number): ScreenBox {
  const marginLeft = isSquare ? 14 : 4 + MARKER_WIDTH * Math.min(2, Math.max(1, channels));
  const marginRight = 14;
  const marginTop = 12;
  const marginBottom = 6;
  return {
    x: marginLeft, y: marginTop,
    width: width - marginLeft - marginRight, height: height - marginTop - marginBottom,
    columns: isSquare ? DIVISIONS_UP : DIVISIONS_ACROSS, rows: DIVISIONS_UP,
  };
}
