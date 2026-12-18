// An oscilloscope for scope(...) and constellation(...): a dark screen with a graticule, per channel volts per division,
// time per division, switch-on or steady state, YT or XY, and an eye diagram for modulated signals.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { ScopeDescription, ScopeRun } from "../engine/engine_client.ts";
import {
  drawAxisNames, drawCursorCross, drawCursorLine, drawEyeTrace, drawGraticule, drawGroundMarker, drawReadoutBox,
  drawScreenBackground, drawTimeTrace, drawTriggerMarker, drawXyTrace, getChannelColor, measureScreenBox, placeTime,
  placeValue, readTimeAt, readValueAt, type ChannelTrace, type ScreenBox, type TimeWindow,
} from "./scope_drawing.ts";
import {
  DIVISIONS_ACROSS, DIVISIONS_UP, findRisingCrossing, findStepIndexAtLeast, formatPerDivision, formatWithPrefix, measureRunDuration, measureValueRange,
  nameChannelPair, pickChannelSettings, pickSecondsPerDivision, readStepAtIndex, stepScale, type ChannelSetting, type ValueRange,
} from "./scope_scale.ts";

type ScopeMode = "transient" | "steady";
type ScopePicture = "yt" | "xy" | "eye" | "dots";

const MAXIMUM_WIDTH = 720;
const MAXIMUM_SQUARE_WIDTH = 440;
/** How many periods a steady picture shows at first. */
const STEADY_PERIODS = 2;

/** Joins the ranges of a channel in both runs, so one scale fits both. */
function joinRanges(first: ValueRange | null, second: ValueRange | null): ValueRange | null {
  if (!first || !second) return first ?? second;
  return { minimum: Math.min(first.minimum, second.minimum), maximum: Math.max(first.maximum, second.maximum) };
}

/** Picks one scale for both axes of a constellation, centered on 0, so the picture keeps its shape. */
function pickSquareSettings(scope: ScopeDescription): ChannelSetting[] {
  const peaks = scope.transient.values.map((values) => measureValueRange(values)).flatMap((range) => (range ? [range.minimum, range.maximum] : []));
  const peak = Math.max(0, ...peaks.map(Math.abs));
  const scaleIndex = findStepIndexAtLeast((peak || 1) / ((DIVISIONS_UP / 2) * 0.95));
  return scope.channels.map(() => ({ scaleIndex, center: 0, lane: 0 }));
}

export class ScopeView {
  readonly element: HTMLElement;
  private readonly canvas = createElement("canvas", { class: "scope-canvas", tabindex: "0" });
  private readonly controls = createElement("div", { class: "scope-controls" });
  private readonly resizeObserver: ResizeObserver;
  private readonly modeButtons = new Map<ScopeMode, HTMLButtonElement>();
  private readonly pictureButtons = new Map<ScopePicture, HTMLButtonElement>();
  private mode: ScopeMode = "transient";
  private picture: ScopePicture;
  private readonly channelsOn: boolean[];
  private readonly settings: ChannelSetting[];
  private window: TimeWindow = { start: 0, secondsPerDivision: 1 };
  private triggerTime: number | null = null;
  private width = 0;
  private height = 0;
  private hover: { x: number; y: number } | null = null;
  private drag: { x: number; start: number } | null = null;
  private frame = 0;
  /** Wheel movement not yet turned into a zoom step: a trackpad sends many small ones. */
  private wheelAmount = 0;

  constructor(private readonly scope: ScopeDescription) {
    this.picture = scope.display === "dots" ? "dots" : scope.display === "xy" ? "xy" : "yt";
    this.channelsOn = scope.channels.map(() => true);
    this.settings = this.picture === "dots" ? pickSquareSettings(scope) : this.pickAutoSettings();
    this.resetTimeWindow();
    const head = createElement("div", { class: "plot-head scope-head" },
      createElement("span", { class: "plot-item" }, this.describeHead()), this.createToggles());
    const screen = createElement("div", { class: `scope-screen${this.picture === "dots" ? " square" : ""}` }, this.canvas);
    this.element = createElement("div", { class: "scope" }, head, screen, this.controls);
    this.updateControls();
    this.resizeObserver = new ResizeObserver(() => this.fitCanvas());
    this.resizeObserver.observe(screen);
    this.listenToPointer();
  }

  stopScope(): void {
    this.resizeObserver.disconnect();
    cancelAnimationFrame(this.frame);
  }

  private describeHead(): string {
    const count = this.scope.channels.length;
    if (this.picture === "dots") return `constellation · ${this.scope.transient.values[0]?.length ?? 0} symbols`;
    return `scope · ${count} channel${count === 1 ? "" : "s"}`;
  }

  private get run(): ScopeRun {
    return this.mode === "steady" && this.scope.steady ? this.scope.steady : this.scope.transient;
  }

  private pickAutoSettings(): ChannelSetting[] {
    const ranges = this.scope.channels.map((_, index) => joinRanges(
      measureValueRange(this.scope.transient.values[index] ?? []),
      measureValueRange(this.scope.steady?.values[index] ?? []),
    ));
    return pickChannelSettings(ranges);
  }

  /** Sets the time window of the mode: all of the switch-on, or a few periods from a rising edge of CH1 once steady. */
  private resetTimeWindow(): void {
    const run = this.run;
    const duration = measureRunDuration(run);
    this.triggerTime = null;
    if (this.mode === "transient") {
      this.triggerTime = this.scope.steady ? run.start : null;
      this.window = { start: run.start, secondsPerDivision: pickSecondsPerDivision(duration) };
      return;
    }
    const period = this.scope.period;
    const firstValues = run.values[0] ?? [];
    const searchEnd = period ? Math.min(firstValues.length, Math.ceil((2 * period) / run.step)) : firstValues.length;
    const crossing = period ? findRisingCrossing(firstValues, 0, searchEnd) : null;
    const start = run.start + (crossing ?? 0) * run.step;
    const remaining = run.start + duration - start;
    const shown = period ? Math.min(remaining, STEADY_PERIODS * period) : remaining;
    if (crossing !== null) this.triggerTime = start;
    this.window = { start, secondsPerDivision: pickSecondsPerDivision(shown) };
  }

  private createToggles(): HTMLElement {
    const toggles = createElement("div", { class: "plot-tools scope-toggles" });
    // A constellation has symbols, not times, so it has no switch-on or steady state.
    if (this.picture !== "dots" && (this.scope.steady || this.scope.steadyNote)) {
      const group = createElement("div", { class: "scope-segments", role: "group", "aria-label": "When" });
      for (const [mode, label, title] of [
        ["transient", "Switch-on", "From the moment the circuit is switched on"],
        ["steady", "Steady state", "Once the start has died away"],
      ] as const) {
        const button = createButton(label, "scope-segment", () => this.chooseMode(mode));
        button.title = title;
        if (mode === "steady" && !this.scope.steady) {
          button.disabled = true;
          button.title = `No steady state: ${this.scope.steadyNote ?? "the sources do not repeat"}`;
        }
        this.modeButtons.set(mode, button);
        group.append(button);
      }
      toggles.append(group);
    }
    if (this.picture === "dots") return toggles;
    const pictures: [ScopePicture, string, string][] = [["yt", "YT", "Values against time"]];
    if (this.scope.channels.length >= 2) pictures.push(["xy", "XY", "CH1 across, CH2 up"]);
    if (this.scope.symbolStep) pictures.push(["eye", "Eye", "Eye diagram: every two symbols on top of each other"]);
    if (pictures.length > 1) {
      const group = createElement("div", { class: "scope-segments", role: "group", "aria-label": "Picture" });
      for (const [picture, label, title] of pictures) {
        const button = createButton(label, "scope-segment", () => this.choosePicture(picture));
        button.title = title;
        this.pictureButtons.set(picture, button);
        group.append(button);
      }
      toggles.append(group);
    }
    return toggles;
  }

  private chooseMode(mode: ScopeMode): void {
    if (mode === this.mode) return;
    this.mode = mode;
    this.resetTimeWindow();
    this.updateControls();
  }

  private choosePicture(picture: ScopePicture): void {
    if (picture === this.picture) return;
    this.picture = picture;
    this.updateControls();
  }

  /** Rebuilds the readout line under the screen, whose parts are also the knobs. */
  private updateControls(): void {
    for (const [mode, button] of this.modeButtons) button.setAttribute("aria-pressed", String(mode === this.mode));
    for (const [picture, button] of this.pictureButtons) button.setAttribute("aria-pressed", String(picture === this.picture));
    const parts: HTMLElement[] = [];
    if (this.picture === "dots") {
      const unit = this.scope.channels[0]?.unit ?? "";
      for (let pair = 0; pair + 1 < this.scope.channels.length; pair += 2) parts.push(this.createPairChip(pair));
      parts.push(this.createScaleKnob("both axes", 0, unit, true));
    } else {
      this.scope.channels.forEach((channel, index) => parts.push(this.createChannelKnob(index, channel.label, channel.unit)));
      parts.push(this.createTimeKnob());
    }
    if (this.modeButtons.size > 0) parts.push(createElement("span", { class: "scope-tag" }, this.mode === "steady" ? "steady" : "switch-on"));
    this.controls.replaceChildren(...parts);
    this.requestDrawing();
  }

  private createChannelKnob(index: number, label: string, unit: string): HTMLElement {
    const isOn = this.channelsOn[index] ?? true;
    const name = `CH${index + 1}`;
    const chip = createButton(`${name} ${label}`, `scope-chip${isOn ? "" : " off"}`, () => {
      this.channelsOn[index] = !isOn;
      this.updateControls();
    });
    chip.title = `${isOn ? "Hide" : "Show"} ${name}`;
    chip.style.setProperty("--channel-color", getChannelColor(index));
    chip.setAttribute("aria-pressed", String(isOn));
    return createElement("span", { class: "scope-knob" }, chip, this.createScaleKnob(name, index, unit, false));
  }

  /** A chip that shows or hides a pair of a constellation, named by what its two labels share ("received" for "received I" and "received Q"). */
  private createPairChip(pair: number): HTMLElement {
    const vertical = pair + 1;
    const isOn = this.channelsOn[vertical] ?? true;
    const labels = [this.scope.channels[pair]?.label ?? "", this.scope.channels[vertical]?.label ?? ""];
    const name = nameChannelPair(labels[0] ?? "", labels[1] ?? "");
    const chip = createButton(`${pair === 0 ? "●" : "○"} ${name}`, `scope-chip${isOn ? "" : " off"}`, () => {
      this.channelsOn[vertical] = !isOn;
      this.updateControls();
    });
    chip.title = `${isOn ? "Hide" : "Show"} ${labels.join(" and ")}`;
    chip.style.setProperty("--channel-color", getChannelColor(pair));
    chip.setAttribute("aria-pressed", String(isOn));
    return chip;
  }

  /** A volts per division readout with − and + buttons, in 1-2-5 steps. */
  private createScaleKnob(name: string, index: number, unit: string, isShared: boolean): HTMLElement {
    const setting = this.settings[index];
    if (!setting) return createElement("span");
    const changeScale = (change: number): void => {
      const targets = isShared ? this.settings : [setting];
      for (const target of targets) target.scaleIndex += change;
      this.updateControls();
    };
    return createElement("span", { class: "scope-scale" },
      createButton("−", "scope-step", () => changeScale(-1), `Smaller ${name} scale (zoom in)`),
      createElement("span", { class: "scope-value" }, formatPerDivision(readStepAtIndex(setting.scaleIndex), unit)),
      createButton("+", "scope-step", () => changeScale(1), `Larger ${name} scale (zoom out)`));
  }

  private createTimeKnob(): HTMLElement {
    if (this.picture === "eye" && this.scope.symbolStep) {
      return createElement("span", { class: "scope-knob" }, createElement("span", { class: "scope-value" },
        `${formatPerDivision((2 * this.scope.symbolStep) / DIVISIONS_ACROSS, "s")} · 2 symbols`));
    }
    if (this.picture !== "yt") return createElement("span", { class: "scope-knob" }, createElement("span", { class: "scope-value" }, "CH1 → x · CH2 → y"));
    return createElement("span", { class: "scope-knob" }, createElement("span", { class: "scope-scale" },
      createButton("−", "scope-step", () => this.zoomTime(-1, null), "Less time per division"),
      createElement("span", { class: "scope-value" }, formatPerDivision(this.window.secondsPerDivision, "s")),
      createButton("+", "scope-step", () => this.zoomTime(1, null), "More time per division")));
  }

  /** Steps the time per division, keeping the time under `x` (or the left edge) in place. */
  private zoomTime(change: number, x: number | null): void {
    const box = this.measureBox();
    const anchorX = x ?? box.x;
    const anchorTime = readTimeAt(box, this.window, anchorX);
    const secondsPerDivision = stepScale(this.window.secondsPerDivision, change);
    const start = anchorTime - ((anchorX - box.x) / box.width) * secondsPerDivision * DIVISIONS_ACROSS;
    this.window = { start, secondsPerDivision };
    this.updateControls();
  }

  private measureBox(): ScreenBox {
    return measureScreenBox(this.width, this.height, this.picture === "dots", this.scope.channels.length);
  }

  private fitCanvas(): void {
    const container = this.canvas.parentElement;
    if (!container) return;
    const isSquare = this.picture === "dots";
    const width = Math.max(240, Math.min(container.clientWidth, isSquare ? MAXIMUM_SQUARE_WIDTH : MAXIMUM_WIDTH));
    const box = measureScreenBox(width, 1000, isSquare, this.scope.channels.length);
    const height = Math.round(box.y + (box.width * box.rows) / box.columns + (1000 - box.y - box.height));
    if (width === this.width && height === this.height) return;
    this.width = width;
    this.height = height;
    this.canvas.style.width = `${width}px`;
    this.canvas.style.height = `${height}px`;
    this.canvas.width = Math.round(width * devicePixelRatio);
    this.canvas.height = Math.round(height * devicePixelRatio);
    this.requestDrawing();
  }

  private requestDrawing(): void {
    cancelAnimationFrame(this.frame);
    this.frame = requestAnimationFrame(() => this.drawScope());
  }

  private listVisibleTraces(): ChannelTrace[] {
    const run = this.run;
    return this.scope.channels.flatMap((channel, index) => {
      const setting = this.settings[index];
      if (!this.channelsOn[index] || !setting) return [];
      return [{ index, channel, setting, values: run.values[index] ?? [] }];
    });
  }

  private listAllTraces(): ChannelTrace[] {
    return this.scope.channels.flatMap((channel, index) => {
      const setting = this.settings[index];
      return setting ? [{ index, channel, setting, values: this.run.values[index] ?? [] }] : [];
    });
  }

  private drawScope(): void {
    const context = this.canvas.getContext("2d");
    if (!context || this.width === 0) return;
    context.setTransform(devicePixelRatio, 0, 0, devicePixelRatio, 0, 0);
    const box = this.measureBox();
    drawScreenBackground(context, this.width, this.height);
    drawGraticule(context, box);
    if (this.picture === "yt" || this.picture === "eye") this.drawTimePicture(context, box);
    else this.drawXyPicture(context, box);
  }

  private drawTimePicture(context: CanvasRenderingContext2D, box: ScreenBox): void {
    const traces = this.listVisibleTraces();
    const run = this.run;
    const symbolStep = this.scope.symbolStep;
    for (const trace of traces) {
      if (this.picture === "eye" && symbolStep) drawEyeTrace(context, box, run, trace, symbolStep);
      else drawTimeTrace(context, box, this.window, run, trace);
    }
    const markers: number[] = [];
    for (const trace of traces) {
      const y = placeValue(box, trace.setting, 0);
      const overlaps = markers.filter((other) => Math.abs(other - y) < 13).length;
      drawGroundMarker(context, box, trace, overlaps);
      markers.push(y);
    }
    const first = this.listAllTraces()[0];
    if (this.picture === "yt" && this.triggerTime !== null && first) {
      const x = placeTime(box, this.window, this.triggerTime);
      const values = first.values;
      const range = measureValueRange(values);
      const level = this.mode === "steady" && range ? (range.minimum + range.maximum) / 2 : NaN;
      if (x >= box.x && x <= box.x + box.width) drawTriggerMarker(context, box, x, placeValue(box, first.setting, level), getChannelColor(0));
    }
    if (this.hover && this.picture === "yt") this.drawTimeReadout(context, box, traces);
  }

  /** Shows the time under the cursor and each channel's value there. */
  private drawTimeReadout(context: CanvasRenderingContext2D, box: ScreenBox, traces: ChannelTrace[]): void {
    if (!this.hover) return;
    const run = this.run;
    const x = Math.min(box.x + box.width, Math.max(box.x, this.hover.x));
    const time = readTimeAt(box, this.window, x);
    const sample = Math.round((time - run.start) / run.step);
    drawCursorLine(context, box, x);
    const origin = this.triggerTime ?? run.start;
    const lines: [string, string][] = [[`t ${formatWithPrefix(time - origin, "s", 4)}`, "rgba(225, 232, 242, 0.9)"]];
    for (const trace of traces) {
      const value = trace.values[sample];
      if (value === undefined) continue;
      lines.push([`CH${trace.index + 1} ${formatWithPrefix(value, trace.channel.unit, 4)}`, getChannelColor(trace.index)]);
      context.save();
      context.fillStyle = getChannelColor(trace.index);
      context.beginPath();
      context.arc(x, placeValue(box, trace.setting, value), 3, 0, 2 * Math.PI);
      context.fill();
      context.restore();
    }
    drawReadoutBox(context, box, lines);
  }

  /** Draws CH1 against CH2 (and CH3 against CH4), as lines or as dots. */
  private drawXyPicture(context: CanvasRenderingContext2D, box: ScreenBox): void {
    const traces = this.listAllTraces();
    for (let pair = 0; pair + 1 < traces.length; pair += 2) {
      const horizontal = traces[pair];
      const vertical = traces[pair + 1];
      if (!horizontal || !vertical || !this.channelsOn[vertical.index]) continue;
      drawXyTrace(context, box, horizontal, vertical, this.picture !== "dots" ? "line" : pair === 0 ? "dots" : "rings");
      if (pair === 0) drawAxisNames(context, box, horizontal, vertical);
    }
    const [horizontal, vertical] = traces;
    if (this.hover && horizontal && vertical) {
      const { x, y } = this.hover;
      drawCursorCross(context, box, x, y);
      const divisionWidth = box.width / box.columns;
      const valueX = horizontal.setting.center + ((x - box.x - box.width / 2) / divisionWidth) * readStepAtIndex(horizontal.setting.scaleIndex);
      drawReadoutBox(context, box, [
        [`${horizontal.channel.label || "x"} ${formatWithPrefix(valueX, horizontal.channel.unit, 3)}`, getChannelColor(horizontal.index)],
        [`${vertical.channel.label || "y"} ${formatWithPrefix(readValueAt(box, vertical.setting, y), vertical.channel.unit, 3)}`, getChannelColor(vertical.index)],
      ]);
    }
  }

  private listenToPointer(): void {
    const canvas = this.canvas;
    canvas.addEventListener("pointermove", (event) => {
      this.hover = { x: event.offsetX, y: event.offsetY };
      if (this.drag && this.picture === "yt") {
        const box = this.measureBox();
        const secondsPerPixel = (this.window.secondsPerDivision * DIVISIONS_ACROSS) / box.width;
        this.window = { ...this.window, start: this.drag.start - (event.offsetX - this.drag.x) * secondsPerPixel };
      }
      this.requestDrawing();
    });
    canvas.addEventListener("pointerleave", () => {
      this.hover = null;
      this.requestDrawing();
    });
    canvas.addEventListener("pointerdown", (event) => {
      if (this.picture !== "yt") return;
      canvas.setPointerCapture(event.pointerId);
      this.drag = { x: event.offsetX, start: this.window.start };
    });
    canvas.addEventListener("pointerup", () => {
      this.drag = null;
    });
    // A plain wheel scrolls the page. A pinch arrives as a wheel with Ctrl.
    canvas.addEventListener("wheel", (event) => {
      if ((!event.ctrlKey && !event.metaKey) || this.picture !== "yt") return;
      event.preventDefault();
      this.wheelAmount += event.deltaY;
      if (Math.abs(this.wheelAmount) < 40) return;
      this.zoomTime(this.wheelAmount > 0 ? 1 : -1, event.offsetX);
      this.wheelAmount = 0;
    }, { passive: false });
    canvas.addEventListener("dblclick", () => {
      this.resetTimeWindow();
      this.updateControls();
    });
  }
}
