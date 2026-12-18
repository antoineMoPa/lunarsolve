// What bode(...) shows: the gain and phase of circuits and digital filters on one log frequency axis,
// a chip per system to hide it, and a cursor that reads every system at the pointer. pzmap(...) opens the same
// view on the poles and zeros; a switch goes between both.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { BodeDescription } from "../engine/engine_client.ts";
import { drawBode, drawBodeCursor, measureBodeLayout, type BodeTrace } from "./bode_drawing.ts";
import { drawPoleZeroMaps } from "./pz_drawing.ts";
import { getChannelColor } from "./scope_drawing.ts";

type BodePicture = "bode" | "pz";

const MAXIMUM_WIDTH = 720;
const HEIGHT_PER_WIDTH = 0.72;

export class BodeView {
  readonly element: HTMLElement;
  private readonly canvas = createElement("canvas", { class: "scope-canvas bode-canvas", tabindex: "0" });
  private readonly resizeObserver: ResizeObserver;
  private readonly systemsOn: boolean[];
  private width = 0;
  private height = 0;
  private pointerX: number | null = null;
  private picture: BodePicture;
  private readonly pictureButtons = new Map<BodePicture, HTMLButtonElement>();

  constructor(private readonly bode: BodeDescription) {
    this.systemsOn = bode.systems.map(() => true);
    this.picture = bode.view === "pz" ? "pz" : "bode";
    const count = bode.systems.length;
    const head = createElement("div", { class: "plot-head scope-head" },
      createElement("span", { class: "plot-item" }, `${count} system${count === 1 ? "" : "s"}`),
      this.createPictureSwitch(),
      this.createSystemChips());
    const screen = createElement("div", { class: "scope-screen" }, this.canvas);
    this.element = createElement("div", { class: "scope bode" }, head, screen);
    this.canvas.setAttribute("role", "img");
    this.canvas.setAttribute("aria-label", `Bode plot of ${bode.systems.map((system) => system.label).join(", ")}`);
    this.resizeObserver = new ResizeObserver(() => this.fitCanvas());
    this.resizeObserver.observe(screen);
    this.canvas.addEventListener("pointermove", (event) => {
      this.pointerX = event.offsetX;
      this.drawPicture();
    });
    this.canvas.addEventListener("pointerleave", () => {
      this.pointerX = null;
      this.drawPicture();
    });
  }

  stopBode(): void {
    this.resizeObserver.disconnect();
  }

  /** Bode plot or pole-zero map. */
  private createPictureSwitch(): HTMLElement {
    const segments = createElement("div", { class: "scope-segments" });
    for (const [picture, label] of [["bode", "Bode"], ["pz", "Poles & zeros"]] as const) {
      const button = createButton(label, "scope-segment", () => {
        this.picture = picture;
        this.updatePictureButtons();
        this.drawPicture();
      }, label === "Bode" ? "Bode plot" : "Poles and zeros");
      this.pictureButtons.set(picture, button);
      segments.append(button);
    }
    this.updatePictureButtons();
    return segments;
  }

  private updatePictureButtons(): void {
    for (const [picture, button] of this.pictureButtons) button.setAttribute("aria-pressed", String(picture === this.picture));
  }

  /** A chip per system, in its color: a click hides or shows it. */
  private createSystemChips(): HTMLElement {
    const chips = createElement("div", { class: "scope-toggles bode-systems" });
    this.bode.systems.forEach((system, index) => {
      const chip = createButton(system.label, "scope-segment bode-system", () => {
        this.systemsOn[index] = !this.systemsOn[index];
        chip.setAttribute("aria-pressed", String(this.systemsOn[index]));
        this.drawPicture();
      }, `Show or hide ${system.label}`);
      chip.setAttribute("aria-pressed", "true");
      chip.style.setProperty("--system-color", getChannelColor(index));
      chips.append(chip);
    });
    return chips;
  }

  private listShownTraces(): BodeTrace[] {
    return this.bode.systems.flatMap((system, index) => (this.systemsOn[index] ? [{ index, system }] : []));
  }

  private fitCanvas(): void {
    const container = this.canvas.parentElement;
    if (!container) return;
    const width = Math.max(320, Math.min(container.clientWidth - 20, MAXIMUM_WIDTH));
    const height = Math.round(width * HEIGHT_PER_WIDTH);
    if (width === this.width && height === this.height) return;
    this.width = width;
    this.height = height;
    const ratio = window.devicePixelRatio || 1;
    this.canvas.width = Math.round(width * ratio);
    this.canvas.height = Math.round(height * ratio);
    this.canvas.style.width = `${width}px`;
    this.canvas.style.height = `${height}px`;
    this.drawPicture();
  }

  private drawPicture(): void {
    const context = this.canvas.getContext("2d");
    if (!context || this.width === 0) return;
    const ratio = window.devicePixelRatio || 1;
    context.setTransform(ratio, 0, 0, ratio, 0, 0);
    context.fillStyle = "#101318";
    context.fillRect(0, 0, this.width, this.height);
    const traces = this.listShownTraces();
    const all = this.bode.systems.map((system, index) => ({ index, system }));
    if (this.picture === "pz") {
      drawPoleZeroMaps(context, this.width, this.height, all, traces);
      return;
    }
    // The axes keep the scale of every system, so hiding one does not move the others.
    const layout = measureBodeLayout(this.width, this.height, all);
    drawBode(context, layout, traces);
    const x = this.pointerX;
    if (x !== null && x >= layout.gain.x && x <= layout.gain.x + layout.gain.width) drawBodeCursor(context, layout, traces, x);
  }
}
