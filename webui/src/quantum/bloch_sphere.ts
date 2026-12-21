// One qubit on the Bloch sphere: |0> at the top, |1> at the bottom, |+> and |i> on the equator.
// Drawn on a 2D canvas with an orthographic camera. Dragging turns the camera.

import { plotTheme } from "../plots/plot_colors.ts";
import { createElement } from "../shared/dom_helpers.ts";

type Vector = [x: number, y: number, z: number];

const SIZE = 190;
const RADIUS = 66;
const MAXIMUM_PITCH = 1.4;
const ARROW_COLOR = "#7aa2ff";
const TRAIL_COLOR = "#7aa2ff55";
const AXIS_LABELS: { point: Vector; text: string }[] = [
  { point: [0, 0, 1], text: "|0⟩" },
  { point: [0, 0, -1], text: "|1⟩" },
  { point: [1, 0, 0], text: "|+⟩" },
  { point: [-1, 0, 0], text: "|−⟩" },
  { point: [0, 1, 0], text: "|i⟩" },
];

/** Where a point of the sphere lands: u to the right, v up, and its depth toward the camera. */
interface Projected { u: number; v: number; depth: number }

export class BlochSphere {
  readonly element: HTMLElement;
  private readonly canvas = createElement("canvas", { class: "bloch-canvas", role: "img" });
  private readonly caption = createElement("div", { class: "bloch-caption" });
  private vector: Vector = [0, 0, 1];
  private trail: Vector[] = [];
  private yaw = -0.45;
  private pitch = 0.32;

  constructor(private readonly qubit: number) {
    this.element = createElement("div", { class: "bloch" }, this.canvas, this.caption);
    this.listenToDrags();
  }

  /** The path that an animated state draws, behind the arrow. */
  showTrail(trail: Vector[]): void {
    this.trail = trail;
    this.drawSphere();
  }

  showVector(vector: Vector): void {
    this.vector = vector;
    const [x, y, z] = vector;
    const length = Math.hypot(x, y, z);
    const lengthNote = length < 0.999 ? ` · length ${length.toFixed(2)}` : "";
    this.caption.textContent = `qubit ${this.qubit}${lengthNote}`;
    this.canvas.setAttribute("aria-label", `Bloch sphere of qubit ${this.qubit}: x ${x.toFixed(2)}, y ${y.toFixed(2)}, z ${z.toFixed(2)}`);
    this.canvas.title = `x = ${x.toFixed(3)}, y = ${y.toFixed(3)}, z = ${z.toFixed(3)}`;
    this.drawSphere();
  }

  private listenToDrags(): void {
    let last: { x: number; y: number } | null = null;
    this.canvas.addEventListener("pointerdown", (event) => {
      last = { x: event.clientX, y: event.clientY };
      this.canvas.setPointerCapture(event.pointerId);
    });
    this.canvas.addEventListener("pointermove", (event) => {
      if (!last) return;
      this.yaw -= (event.clientX - last.x) * 0.012;
      this.pitch = Math.max(-MAXIMUM_PITCH, Math.min(MAXIMUM_PITCH, this.pitch + (event.clientY - last.y) * 0.012));
      last = { x: event.clientX, y: event.clientY };
      this.drawSphere();
    });
    const endDrag = () => { last = null; };
    this.canvas.addEventListener("pointerup", endDrag);
    this.canvas.addEventListener("pointercancel", endDrag);
  }

  private projectPoint([x, y, z]: Vector): Projected {
    const front = x * Math.cos(this.yaw) - y * Math.sin(this.yaw);
    const right = x * Math.sin(this.yaw) + y * Math.cos(this.yaw);
    return {
      u: right,
      v: z * Math.cos(this.pitch) - front * Math.sin(this.pitch),
      depth: front * Math.cos(this.pitch) + z * Math.sin(this.pitch),
    };
  }

  private drawSphere(): void {
    const scale = window.devicePixelRatio || 1;
    if (this.canvas.width !== SIZE * scale) {
      this.canvas.width = this.canvas.height = SIZE * scale;
      this.canvas.style.width = this.canvas.style.height = `${SIZE}px`;
    }
    const context = this.canvas.getContext("2d");
    if (!context) return;
    context.setTransform(scale, 0, 0, scale, 0, 0);
    context.clearRect(0, 0, SIZE, SIZE);
    const toScreen = (point: Projected): [number, number] => [SIZE / 2 + point.u * RADIUS, SIZE / 2 - point.v * RADIUS];

    context.strokeStyle = plotTheme.sphereLine;
    context.lineWidth = 1;
    context.beginPath();
    context.arc(SIZE / 2, SIZE / 2, RADIUS, 0, Math.PI * 2);
    context.stroke();
    this.drawCircle(context, toScreen, (angle) => [Math.cos(angle), Math.sin(angle), 0]);
    this.drawCircle(context, toScreen, (angle) => [Math.cos(angle), 0, Math.sin(angle)]);
    this.drawCircle(context, toScreen, (angle) => [0, Math.cos(angle), Math.sin(angle)]);
    this.drawAxes(context, toScreen);
    this.drawTrail(context, toScreen);
    this.drawArrow(context, toScreen);
  }

  /** A great circle: dashed and dark behind the sphere. */
  private drawCircle(context: CanvasRenderingContext2D, toScreen: (point: Projected) => [number, number], pointAt: (angle: number) => Vector): void {
    const segments = 72;
    for (let index = 0; index < segments; index++) {
      const start = this.projectPoint(pointAt((index / segments) * Math.PI * 2));
      const end = this.projectPoint(pointAt(((index + 1) / segments) * Math.PI * 2));
      const isBehind = start.depth + end.depth < 0;
      context.strokeStyle = isBehind ? plotTheme.sphereBackLine : plotTheme.sphereLine;
      context.beginPath();
      context.moveTo(...toScreen(start));
      context.lineTo(...toScreen(end));
      context.stroke();
    }
  }

  private drawAxes(context: CanvasRenderingContext2D, toScreen: (point: Projected) => [number, number]): void {
    context.font = "11px -apple-system, system-ui, sans-serif";
    context.textAlign = "center";
    context.textBaseline = "middle";
    for (const { point, text } of AXIS_LABELS) {
      const projected = this.projectPoint(point);
      context.strokeStyle = projected.depth < 0 ? plotTheme.sphereBackLine : plotTheme.sphereLine;
      context.beginPath();
      context.moveTo(SIZE / 2, SIZE / 2);
      context.lineTo(...toScreen(projected));
      context.stroke();
      const label = this.projectPoint([point[0] * 1.24, point[1] * 1.24, point[2] * 1.24]);
      context.fillStyle = projected.depth < -0.3 ? plotTheme.sphereBackLine : plotTheme.label;
      context.fillText(text, ...toScreen(label));
    }
  }

  private drawTrail(context: CanvasRenderingContext2D, toScreen: (point: Projected) => [number, number]): void {
    if (this.trail.length < 2) return;
    context.strokeStyle = TRAIL_COLOR;
    context.lineWidth = 1.5;
    context.beginPath();
    this.trail.forEach((point, index) => {
      const [u, v] = toScreen(this.projectPoint(point));
      if (index === 0) context.moveTo(u, v);
      else context.lineTo(u, v);
    });
    context.stroke();
  }

  private drawArrow(context: CanvasRenderingContext2D, toScreen: (point: Projected) => [number, number]): void {
    const [x, y, z] = this.vector;
    const tip = toScreen(this.projectPoint(this.vector));
    context.strokeStyle = context.fillStyle = ARROW_COLOR;
    context.lineWidth = 2.5;
    context.beginPath();
    context.moveTo(SIZE / 2, SIZE / 2);
    context.lineTo(...tip);
    context.stroke();
    context.beginPath();
    context.arc(...tip, Math.hypot(x, y, z) < 0.02 ? 4 : 3.5, 0, Math.PI * 2);
    context.fill();
  }
}
