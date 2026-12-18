// Play, pause and scrub bar of animated plots. Every kind of plot uses this one.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { Range } from "../engine/engine_client.ts";

/** How many values of `t` pass in one second. */
const TIME_SPEED = 1;
const SLIDER_STEPS = 1000;

export class AnimationPlayer {
  readonly element: HTMLElement;
  private readonly playButton: HTMLButtonElement;
  private readonly slider = createElement("input", { type: "range", min: "0", max: String(SLIDER_STEPS), value: "0", "aria-label": "Time t" });
  private readonly readout = createElement("span", { class: "player-readout" });
  private time: number;
  private isPlaying = true;
  private isStopped = false;
  private hasBeenInPage = false;
  private lastTick = 0;
  private frame = 0;

  constructor(private readonly range: Range, private readonly showTime: (time: number) => void) {
    this.time = range[0];
    this.playButton = createButton("⏸", "", () => this.togglePlaying(), "Pause");
    this.slider.addEventListener("input", () => this.moveTime(range[0] + (Number(this.slider.value) / SLIDER_STEPS) * (range[1] - range[0])));
    this.element = createElement("div", { class: "player" }, this.playButton, this.slider, this.readout);
    this.updateControls();
    this.frame = requestAnimationFrame((now) => this.advanceFrame(now));
  }

  /** The current `t`. */
  getTime(): number {
    return this.time;
  }

  /** Ends the loop for good, for a plot that left the page. */
  stopPlayer(): void {
    this.isStopped = true;
    cancelAnimationFrame(this.frame);
    this.slider.disabled = this.playButton.disabled = true;
  }

  private togglePlaying(): void {
    this.isPlaying = !this.isPlaying;
    this.lastTick = 0;
    this.updateControls();
  }

  /** Moves `t` by hand. The animation goes on from there if it was playing. */
  private moveTime(time: number): void {
    this.time = time;
    this.updateControls();
    this.showTime(time);
  }

  private updateControls(): void {
    const [start, end] = this.range;
    this.playButton.textContent = this.isPlaying ? "⏸" : "▶";
    this.playButton.title = this.playButton.ariaLabel = this.isPlaying ? "Pause" : "Play";
    this.slider.value = String(Math.round(((this.time - start) / (end - start)) * SLIDER_STEPS));
    this.readout.textContent = `t = ${this.time.toFixed(2)}`;
  }

  private advanceFrame(now: number): void {
    if (this.isStopped) return;
    // A cell that was cleared or rerun leaves the page: the animation stops with it.
    if (this.element.isConnected) this.hasBeenInPage = true;
    else if (this.hasBeenInPage) return this.stopPlayer();
    if (this.isPlaying && this.element.isConnected) {
      const [start, end] = this.range;
      const seconds = this.lastTick === 0 ? 0 : Math.min(0.25, (now - this.lastTick) / 1000);
      const looped = start + ((this.time - start + seconds * TIME_SPEED) % (end - start));
      this.lastTick = now;
      if (seconds > 0) this.moveTime(looped);
    }
    this.frame = requestAnimationFrame((next) => this.advanceFrame(next));
  }
}
