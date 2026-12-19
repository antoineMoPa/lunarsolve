// heatmap(f) with three unknowns, drawn by the graphics card: a cloud, thicker where the values
// are far from 0, the solid that holds every value beyond a level, or three cuts through the box.

import * as THREE from "three";

import { createButton, createElement } from "../shared/dom_helpers.ts";
import type { Grid, PlotDescription, PlotSource } from "../engine/engine_client.ts";
import { formatReading } from "./axis_ticks.ts";
import type { ColorScale } from "./color_scale.ts";
import { VOLUME_FRAGMENT_SHADER, VOLUME_VERTEX_SHADER } from "./volume_shaders.ts";

const READING_STEPS = 200;

/** In the order of the numbers of the shader. */
const MODES = ["cloud", "surface", "cuts"] as const;
type Mode = (typeof MODES)[number];
const MODE_TITLES: Record<Mode, string> = {
  cloud: "See through: thick where the values are far from 0",
  surface: "A solid that holds every value beyond a level",
  cuts: "Three cuts through the box",
};
/** An average strength below this shows almost nothing. */
const FADED_STRENGTH = 0.08;

export class VolumeView {
  readonly element = createElement("div", { class: "plot-volume" });
  readonly box: THREE.Mesh<THREE.BoxGeometry, THREE.ShaderMaterial>;
  private mode: Mode = "cloud";
  /** Until a person picks one, the first values pick the mode. */
  private hasChosenMode = false;
  private readonly levels = { cloud: 0.5, surface: 0.4 };
  /** Where the cuts are, around the middle of the box. */
  private readonly cuts = new THREE.Vector3();
  private grid: Grid | null = null;
  private readonly colors: THREE.DataTexture;
  private readonly slider = createElement("input", { type: "range", min: "0.01", max: "0.99", step: "0.005" });
  private readonly reading = createElement("output");
  private readonly levelControl = createElement("label", {}, this.slider, this.reading);
  private readonly cutControls: HTMLElement[];
  private readonly buttons = MODES.map((mode) => ({
    mode, button: createButton(mode, "", () => this.chooseMode(mode), MODE_TITLES[mode]),
  }));

  constructor(
    private readonly plot: PlotDescription,
    private readonly source: PlotSource,
    private readonly scale: ColorScale,
    private readonly halfSize: THREE.Vector3,
    private readonly requestDrawing: () => void,
  ) {
    this.colors = scale.createTexture();
    this.box = new THREE.Mesh(new THREE.BoxGeometry(2 * halfSize.x, 2 * halfSize.y, 2 * halfSize.z), new THREE.ShaderMaterial({
      glslVersion: THREE.GLSL3,
      vertexShader: VOLUME_VERTEX_SHADER,
      fragmentShader: VOLUME_FRAGMENT_SHADER,
      // The far sides are always in view, also from inside the box.
      side: THREE.BackSide,
      transparent: true,
      depthTest: false,
      uniforms: {
        field: { value: null }, colors: { value: this.colors }, halfSize: { value: halfSize }, fieldSide: { value: 1 },
        hasBothSides: { value: scale.hasBothSides }, mode: { value: 0 }, cuts: { value: this.cuts }, level: { value: 0 }, light: { value: new THREE.Vector3(0, 0, 1) },
      },
    }));
    this.box.visible = false;
    this.slider.addEventListener("input", () => {
      if (this.mode !== "cuts") this.levels[this.mode] = Number(this.slider.value);
      this.showControls();
    });
    this.cutControls = plot.axes.map((name, axis) => this.createCutControl(name, axis as 0 | 1 | 2));
    this.element.append(createElement("div", { class: "plot-modes" }, ...this.buttons.map(({ button }) => button)),
      this.levelControl, ...this.cutControls);
    this.showControls();
  }

  async loadValues(time: number): Promise<void> {
    const grid = await this.source.sampleGrid(0, this.plot.ranges, time);
    this.grid = grid;
    if (!this.hasChosenMode) {
      // A shape that fades out before the sides of the box is a cloud. One that fills the box hides
      // its inside, so it starts as cuts, unless those are empty, like x*y*z.
      const middle = Math.floor((grid.sides[0] ?? 1) / 2);
      const fillsBox = this.measureLayers(grid, [0, (grid.sides[0] ?? 1) - 1]) >= FADED_STRENGTH;
      this.chooseMode(fillsBox && this.measureLayers(grid, [middle]) >= FADED_STRENGTH ? "cuts" : "cloud");
    }
    this.getTexture()?.dispose();
    this.setUniform("field", this.createTexture(grid));
    this.setUniform("fieldSide", grid.sides[0] ?? 1);
    this.box.visible = true;
  }

  /** The light follows the camera, a little from the upper left. */
  followCamera(camera: THREE.Camera): void {
    this.setUniform("light", new THREE.Vector3(-0.5, 0.65, 0.8).normalize().applyQuaternion(camera.quaternion));
  }

  disposeTextures(): void {
    this.getTexture()?.dispose();
    this.colors.dispose();
  }

  /** What a ray from the camera shows: the surface it meets, or the strongest value of the cloud. */
  readRay(ray: THREE.Ray): { point: THREE.Vector3; value: number } | null {
    const bounds = new THREE.Box3(this.halfSize.clone().negate(), this.halfSize);
    const start = bounds.containsPoint(ray.origin) ? ray.origin.clone() : ray.intersectBox(bounds, new THREE.Vector3());
    if (!start) return null;
    if (this.mode === "cuts") return this.readCuts(ray, bounds);
    const step = (2 * this.halfSize.length()) / READING_STEPS;
    let strongest: { point: THREE.Vector3; value: number; strength: number } | null = null;
    for (let index = 0; index < READING_STEPS; index += 1) {
      const point = start.clone().addScaledVector(ray.direction, step * index);
      if (index > 0 && !bounds.containsPoint(point)) break;
      const value = this.readValue(point);
      const strength = Math.abs(this.scale.measureStrength(value));
      if (this.mode === "surface") {
        if (strength >= this.levels.surface) return { point, value };
      } else if (strength > (strongest?.strength ?? 0.05)) strongest = { point, value, strength };
    }
    return strongest;
  }

  /** The nearest cut with a value. */
  private readCuts(ray: THREE.Ray, bounds: THREE.Box3): { point: THREE.Vector3; value: number } | null {
    const reach = bounds.clone().expandByScalar(1e-4);
    return ([0, 1, 2] as const)
      .map((axis) => (this.cuts.getComponent(axis) - ray.origin.getComponent(axis)) / ray.direction.getComponent(axis))
      .filter((depth) => depth > 0)
      .sort((left, right) => left - right)
      .map((depth) => ray.at(depth, new THREE.Vector3()))
      .filter((point) => reach.containsPoint(point))
      .map((point) => ({ point, value: this.readValue(point) }))
      .find(({ value }) => !Number.isNaN(value)) ?? null;
  }

  /** The average strength on those layers of the grid, along every axis. */
  private measureLayers({ sides: [side = 1], values }: Grid, layers: number[]): number {
    let [total, count] = [0, 0];
    values.forEach((value, index) => {
      const places = [index % side, Math.floor(index / side) % side, Math.floor(index / (side * side))];
      if (Number.isNaN(value) || !places.some((place) => layers.includes(place))) return;
      total += Math.abs(this.scale.measureStrength(value));
      count += 1;
    });
    return count === 0 ? 0 : total / count;
  }

  private createCutControl(name: string, axis: 0 | 1 | 2): HTMLElement {
    const [start, end] = this.plot.ranges[axis] ?? [-1, 1];
    const input = createElement("input", { type: "range", min: "0", max: "1", step: "0.005", value: "0.5", "aria-label": `Cut along ${name}` });
    const reading = createElement("output");
    const moveCut = () => {
      const place = Number(input.value);
      this.cuts.setComponent(axis, (2 * place - 1) * this.halfSize.getComponent(axis));
      reading.textContent = `${name} = ${formatReading(Number((start + (end - start) * place).toPrecision(3)))}`;
      this.requestDrawing();
    };
    input.addEventListener("input", moveCut);
    moveCut();
    return createElement("label", { class: "plot-cut" }, input, reading);
  }

  /** Between the eight nearest points of the grid. */
  private readValue(point: THREE.Vector3): number {
    if (!this.grid) return NaN;
    const { sides: [side = 1], values } = this.grid;
    const places = ([0, 1, 2] as const).map((axis) => {
      const position = Math.max(0, Math.min(1, (point.getComponent(axis) / this.halfSize.getComponent(axis) + 1) / 2)) * (side - 1);
      const low = Math.min(side - 2, Math.floor(position));
      return { low, ratio: position - low, stride: side ** axis };
    });
    let total = 0;
    for (let corner = 0; corner < 8; corner += 1) {
      let [index, weight] = [0, 1];
      places.forEach(({ low, ratio, stride }, axis) => {
        const isHigh = (corner >> axis) & 1;
        index += (low + isHigh) * stride;
        weight *= isHigh ? ratio : 1 - ratio;
      });
      if (weight > 0) total += weight * (values[index] ?? NaN);
    }
    return total;
  }

  private chooseMode(mode: Mode): void {
    this.hasChosenMode = true;
    this.mode = mode;
    this.showControls();
  }

  private showControls(): void {
    this.setUniform("mode", MODES.indexOf(this.mode));
    this.levelControl.hidden = this.mode === "cuts";
    for (const control of this.cutControls) control.hidden = this.mode !== "cuts";
    for (const { mode, button } of this.buttons) button.setAttribute("aria-pressed", String(mode === this.mode));
    this.requestDrawing();
    if (this.mode === "cuts") return;
    const level = this.levels[this.mode];
    this.slider.value = String(level);
    this.slider.setAttribute("aria-label", this.mode === "surface" ? "Level of the surface" : "Thickness of the cloud");
    const value = formatReading(Number(this.scale.findValue(level).toPrecision(3)));
    this.reading.textContent = this.mode === "cloud" ? `thickness ${Math.round(level * 100)}%`
      : this.scale.hasBothSides ? `beyond ±${value}` : `above ${value}`;
    this.setUniform("level", level);
  }

  private setUniform(name: string, value: unknown): void {
    const uniform = this.box.material.uniforms[name];
    if (uniform) uniform.value = value;
  }

  private getTexture(): THREE.Texture | null {
    return this.box.material.uniforms["field"]?.value as THREE.Texture | null;
  }

  /** Half floats, which every graphics card can blend between points. */
  private createTexture({ sides, values }: Grid): THREE.Data3DTexture {
    const texels = new Uint16Array(values.length * 2);
    const one = THREE.DataUtils.toHalfFloat(1);
    values.forEach((value, index) => {
      if (Number.isNaN(value)) return;
      texels[index * 2] = THREE.DataUtils.toHalfFloat(this.scale.measureStrength(value));
      texels[index * 2 + 1] = one;
    });
    const texture = new THREE.Data3DTexture(texels, sides[0], sides[1], sides[2]);
    texture.format = THREE.RGFormat;
    texture.type = THREE.HalfFloatType;
    texture.minFilter = texture.magFilter = THREE.LinearFilter;
    texture.unpackAlignment = 1;
    texture.needsUpdate = true;
    return texture;
  }
}
