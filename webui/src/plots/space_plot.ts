// Surfaces in a box that the person can turn.

import { createElement } from "../shared/dom_helpers.ts";
import type { Mesh, PlotDescription, Range, SpaceItem, SpacePoint } from "../engine/engine_client.ts";
import { formatReading, listTicks } from "./axis_ticks.ts";
import { ColorScale, decodeColor } from "./color_scale.ts";
import { PlotCanvas } from "./plot_canvas.ts";
import { AXIS_COLOR, getItemColor, GRID_COLOR, LABEL_COLOR, LABEL_FONT, TEXT_COLOR } from "./plot_colors.ts";
import { createReadingRow, PlotTooltip } from "./plot_tooltip.ts";
import { listenToPointDrags, type DraggedPicture } from "./space_point_drag.ts";
import { addVectors, AXES, findNearestTriangle, normalizeVector, replaceAxis, scaleVector, SpaceCamera, type Axis, type Ray, type Vector } from "./space_math.ts";
import { getSharedRenderer, releaseItems, type LineItem, type SurfaceItem } from "./space_renderer.ts";
import { createSpaceShapes, measureShapeRanges } from "./space_shapes.ts";
import type { PointMover } from "../geometry/geometry_plot.ts";
import type { PointMove } from "../geometry/point_literal.ts";
import type { VolumeView } from "./volume_view.ts";

const HEIGHT = 460;
/** In a narrower picture the camera steps back, so that the labels on the sides stay inside. */
const NARROWEST_FIT = 1.15;
const FIRST_VIEW = { turn: -0.9, tilt: 0.42, distance: 5.7 };

export class SpacePlot implements DraggedPicture {
  readonly canvas: PlotCanvas;
  readonly element: HTMLElement;
  private readonly message = createElement("div", { class: "plot-message", hidden: "" });
  readonly camera = new SpaceCamera(34);
  /** Every edge of the box, with the corner signs of its ends. */
  private edges: { line: LineItem; ends: [Vector, Vector] }[];
  private ranges: [Range, Range, Range];
  /** Half the size of the box along each axis. The largest is 1. */
  private halfSize: Vector;
  private view = { ...FIRST_VIEW };
  private isStopped = false;
  private readonly surfaces: SurfaceItem[] = [];
  /** What each surface shows, to read its values. */
  private meshes: Mesh[] = [];
  private readonly tooltip = new PlotTooltip();
  private readonly scale: ColorScale | null;
  /** The `t` of animated plots. */
  private time: number;
  private isLoading = false;
  private shapeSurfaces: SurfaceItem[] = [];
  private floor: LineItem;
  /** The point that the person drags, where the pointer put it. */
  private held: { name: string; at: SpacePoint } | null = null;
  private pendingMoveCount = 0;
  private isDragging = false;
  private needsLoading = false;

  /** `loadMeshes` returns one mesh per surface, at a time `t`. A volume shows its values instead. `shapes` are points and segments of draw, and `mover` drags their named points. */
  constructor(
    private plot: PlotDescription,
    private loadMeshes: (time: number) => Promise<Mesh[]>,
    private readonly volume: VolumeView | null = null,
    private shapes: SpaceItem[] = [],
    private readonly mover: PointMover | null = null,
  ) {
    this.scale = plot.colorRange ? new ColorScale(plot.colorRange) : null;
    const [x = [-1, 1], y = [-1, 1], z = [-1, 1]] = plot.ranges;
    this.time = plot.time?.[0] ?? 0;
    this.ranges = [x, y, z];
    this.halfSize = measureBox(plot);
    this.floor = this.createFloor();
    this.edges = this.createBoxEdges();
    this.canvas = new PlotCanvas(`3D plot of ${plot.items.map((item) => item.text).join(", ")}`, HEIGHT, {
      drawPlot: (context, width, height) => this.drawPlot(context, width, height),
      moveView: (moveX, moveY) => this.turnView(moveX, moveY),
      zoomView: (factor) => this.zoomView(factor),
      resetView: () => this.resetView(),
    });
    this.element = createElement("div", { class: "plot-stage" }, this.canvas.element, this.tooltip.element, this.message);
    if (shapes.length > 0) this.showShapes();
    if (mover) listenToPointDrags(this.canvas.element, this);
    if (this.scale) {
      this.canvas.element.addEventListener("pointermove", (event) => this.readPointer(event));
      this.canvas.element.addEventListener("pointerleave", () => this.tooltip.hideTooltip());
    }
    void this.loadSurfaces();
  }

  /** New shapes of the same cell, as a slider or a point moves: the box stays, and only grows to hold them. */
  updateShapes(shapes: SpaceItem[]): void {
    this.shapes = shapes;
    // Under a dragged point, the box holds still: it would move the point away from the pointer.
    const needed = measureShapeRanges(shapes);
    const isInBox = needed.every(([start, end], axis) => start >= this.ranges[axis as Axis][0] && end <= this.ranges[axis as Axis][1]);
    if (!this.held && !isInBox) this.growBox(needed);
    this.showShapes();
  }

  /** The surfaces of the same formulas after a slider moved: the camera stays, and the box only grows. */
  updateSurfaces(plot: PlotDescription, loadMeshes: (time: number) => Promise<Mesh[]>): void {
    this.plot = plot;
    this.loadMeshes = loadMeshes;
    const [x = [-1, 1], y = [-1, 1], z = [-1, 1]] = plot.ranges;
    const isInBox = [x, y, z].every(([start, end], axis) => start >= this.ranges[axis as Axis][0] && end <= this.ranges[axis as Axis][1]);
    if (!isInBox) {
      this.growBox([x, y, z]);
      // The old box cuts them.
      releaseItems(this.surfaces.splice(0));
    }
    void this.loadSurfaces();
  }

  private growBox(needed: [Range, Range, Range]): void {
    this.ranges = this.ranges.map(([start, end], axis) =>
      [Math.min(start, needed[axis]![0]), Math.max(end, needed[axis]![1])]) as [Range, Range, Range];
    this.halfSize = measureBox({ ...this.plot, ranges: this.ranges });
    releaseItems([this.floor, ...this.edges.map(({ line }) => line)]);
    this.floor = this.createFloor();
    this.edges = this.createBoxEdges();
  }

  listMovablePoints(): { name: string; at: SpacePoint }[] {
    if (!this.mover) return [];
    return this.shapes.flatMap((item) => item.shape === "point" && item.label && this.mover?.canMovePoint(item.label, item.at)
      ? [{ name: item.label, at: this.held?.name === item.label ? this.held.at : item.at }] : []);
  }

  holdPoint(name: string, at: SpacePoint): void {
    this.isDragging = true;
    this.held = { name, at };
    this.showShapes();
  }

  movePoint(name: string, move: PointMove): void {
    this.pendingMoveCount += 1;
    void this.mover?.movePoint(name, move).finally(() => {
      this.pendingMoveCount -= 1;
      if (!this.isDragging) this.releasePoint();
    });
  }

  releasePoint(): void {
    this.isDragging = false;
    if (this.pendingMoveCount > 0) return;
    this.held = null;
    this.showShapes();
  }

  /** The held point stays under the pointer while the notebook runs. */
  private showShapes(): void {
    releaseItems(this.shapeSurfaces);
    const held = this.held;
    const shapes = held ? this.shapes.map((item) => (item.shape === "point" && item.label === held.name ? { ...item, at: held.at } : item)) : this.shapes;
    this.shapeSurfaces = createSpaceShapes(shapes, (point) => this.placePointInBox(point));
    this.canvas.requestDrawing();
  }

  stopPlot(): void {
    this.isStopped = true;
    this.canvas.stopCanvas();
    this.volume?.disposeTextures();
    releaseItems([this.floor, ...this.edges.map(({ line }) => line), ...this.surfaces, ...this.shapeSurfaces]);
  }

  resetView(): void {
    this.view = { ...FIRST_VIEW };
    this.canvas.requestDrawing();
  }

  private turnView(moveX: number, moveY: number): void {
    this.view.turn -= moveX * 0.008;
    this.view.tilt = Math.max(-1.55, Math.min(1.55, this.view.tilt + moveY * 0.008));
    this.canvas.requestDrawing();
  }

  private zoomView(factor: number): void {
    this.view.distance = Math.max(0.4, Math.min(15, this.view.distance * factor));
    this.canvas.requestDrawing();
  }

  /** Shows the surfaces at another time. Asks for the latest time only, one request at a time. */
  showTime(time: number): void {
    this.time = time;
    void this.loadSurfaces();
  }

  private async loadSurfaces(): Promise<void> {
    this.needsLoading = true;
    if (this.isLoading) return;
    this.isLoading = true;
    try {
      while (this.needsLoading && !this.isStopped) {
        this.needsLoading = false;
        await this.volume?.loadValues(this.time);
        const meshes = this.volume ? [] : await this.loadMeshes(this.time);
        if (this.isStopped) return;
        this.meshes = meshes;
        meshes.forEach((mesh, index) => this.replaceSurface(mesh, index));
        this.canvas.requestDrawing();
        this.message.hidden = true;
        if (!this.volume && this.shapes.length === 0 && meshes.every((mesh) => mesh.triangles.length === 0)) this.showMessage("Nothing to show in these ranges");
      }
    } catch (error) {
      if (!this.isStopped) this.showMessage(error instanceof Error ? error.message : String(error));
    } finally {
      this.isLoading = false;
    }
  }

  /** The first mesh of an item adds a surface. The next ones, of an animation, replace it. */
  private replaceSurface(mesh: Mesh, index: number): void {
    const old = this.surfaces[index];
    if (old) releaseItems([old]);
    this.surfaces[index] = this.createSurface(mesh, index);
  }

  private showMessage(text: string): void {
    this.message.textContent = text;
    this.message.hidden = false;
  }

  /** From the numbers of the program to the box around the origin. */
  private placeInBox(value: number, axis: Axis): number {
    const [start, end] = this.ranges[axis];
    return (((value - start) / (end - start)) * 2 - 1) * this.halfSize[axis];
  }

  placePointInBox(point: SpacePoint): Vector {
    return [this.placeInBox(point[0], 0), this.placeInBox(point[1], 1), this.placeInBox(point[2], 2)];
  }

  readFromBox(place: Vector): SpacePoint {
    const readAxis = (axis: Axis) => {
      const [start, end] = this.ranges[axis];
      return start + ((place[axis] / this.halfSize[axis] + 1) / 2) * (end - start);
    };
    return [readAxis(0), readAxis(1), readAxis(2)];
  }

  private createSurface(mesh: Mesh, index: number): SurfaceItem {
    const scale = AXES.map((axis) => (2 * this.halfSize[axis]) / (this.ranges[axis][1] - this.ranges[axis][0]));
    return {
      positions: mesh.positions.map((value, part) => this.placeInBox(value, (part % 3) as Axis)),
      // Stretching an axis flattens the normals along it.
      normals: normalizeTriples(mesh.normals.map((value, part) => value / (scale[part % 3] ?? 1))),
      tints: this.scale && mesh.values.length > 0 ? createTints(mesh.values, this.scale) : null,
      triangles: mesh.triangles,
      color: this.scale ? "#ffffff" : getItemColor(index),
      shine: this.scale ? "#111111" : "#333333",
      clip: addVectors(this.halfSize, [1e-4, 1e-4, 1e-4]),
    };
  }

  /** Shows the place and the value under the pointer. */
  private readPointer(event: PointerEvent): void {
    const { width, height } = this.canvas;
    const ray = this.camera.castRay((event.offsetX / width) * 2 - 1, 1 - (event.offsetY / height) * 2);
    const found = event.buttons !== 0 ? null : this.volume ? this.volume.readRay(ray) : this.readSurface(ray);
    if (!found) return this.tooltip.hideTooltip();
    const places = this.readFromBox(found.point);
    const rows = this.plot.axes.map((name, axis) =>
      createReadingRow(null, name, formatReading(Number((places[axis] ?? NaN).toPrecision(3)))));
    rows.push(createReadingRow(`rgb(${this.scale?.getColor(found.value).join(" ")})`, "value", formatReading(Number(found.value.toPrecision(4)))));
    this.tooltip.showRows(rows, event.offsetX, event.offsetY, width, height);
  }

  /** The value of the nearest surface, between the corners of its triangle. */
  private readSurface(ray: Ray): { point: Vector; value: number } | null {
    let nearest: { point: Vector; depth: number; value: number } | null = null;
    this.surfaces.forEach(({ positions, triangles }, index) => {
      const hit = findNearestTriangle(ray, positions, triangles, this.halfSize);
      const values = this.meshes[index]?.values;
      if (!hit || !values || (nearest && hit.depth >= nearest.depth)) return;
      const value = AXES.reduce<number>((total, corner) => total + (values[hit.corners[corner]] ?? NaN) * hit.weights[corner], 0);
      nearest = { point: hit.point, depth: hit.depth, value };
    });
    return nearest;
  }

  private createFloor(): LineItem {
    const [x, y, z] = this.halfSize;
    const points: number[] = [];
    for (const { value } of listTicks(this.ranges[0], 6)) points.push(this.placeInBox(value, 0), -y, -z, this.placeInBox(value, 0), y, -z);
    for (const { value } of listTicks(this.ranges[1], 6)) points.push(-x, this.placeInBox(value, 1), -z, x, this.placeInBox(value, 1), -z);
    return { positions: new Float32Array(points), color: GRID_COLOR };
  }

  private createBoxEdges(): { line: LineItem; ends: [Vector, Vector] }[] {
    const [x, y, z] = this.halfSize;
    const placeCorner = (signs: Vector): Vector => [signs[0] * x, signs[1] * y, signs[2] * z];
    return AXES.flatMap((axis) => [[-1, -1], [-1, 1], [1, -1], [1, 1]].map(([a = 1, b = 1]) => {
      const start: Vector = axis === 0 ? [-1, a, b] : axis === 1 ? [a, -1, b] : [a, b, -1];
      const end = replaceAxis(start, axis, 1);
      return { line: { positions: new Float32Array([...placeCorner(start), ...placeCorner(end)]), color: AXIS_COLOR }, ends: [start, end] };
    }));
  }

  /** Without the three edges of the nearest corner, which would cross the surface. */
  private listVisibleEdges(): LineItem[] {
    const { eye } = this.camera;
    const isNearest = (corner: Vector) => AXES.every((axis) => corner[axis] === (Math.sign(eye[axis]) || 1));
    return this.edges.filter(({ ends }) => !ends.some(isNearest)).map(({ line }) => line);
  }

  private drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void {
    const { turn, tilt, distance } = this.view;
    const direction: Vector = [Math.cos(tilt) * Math.cos(turn), Math.cos(tilt) * Math.sin(turn), Math.sin(tilt)];
    const eye = scaleVector(direction, distance * Math.max(1, NARROWEST_FIT / (width / height)));
    // A little below the center, where the labels need room.
    this.camera.placeCamera(eye, [0, 0, -0.14], width / height);
    const scene = {
      lines: [this.floor, ...this.listVisibleEdges()],
      surfaces: [...this.surfaces, ...this.shapeSurfaces],
      volume: this.volume?.describeVolume() ?? null,
    };
    try {
      const picture = getSharedRenderer().drawScene(scene, this.camera, Math.round(width * devicePixelRatio), Math.round(height * devicePixelRatio));
      context.drawImage(picture, 0, 0, width, height);
    } catch (error) {
      this.showMessage(error instanceof Error ? error.message : String(error));
      return;
    }
    this.drawLabels(context, width, height);
  }

  /** Numbers go along the edges that border the picture, so they stay off the surface. */
  private drawLabels(context: CanvasRenderingContext2D, width: number, height: number): void {
    const [x, y, z] = this.halfSize;
    const nearX = Math.sign(this.camera.eye[0]) || 1;
    const nearY = Math.sign(this.camera.eye[1]) || 1;
    const project = (point: Vector) => {
      const { x: across, y: up } = this.camera.projectPoint(point);
      return { x: ((across + 1) / 2) * width, y: ((1 - up) / 2) * height };
    };
    const corners = [[-x, -y], [-x, y], [x, -y], [x, y]] as const;
    const leftCorner = corners.reduce((best, corner) =>
      project([corner[0], corner[1], 0]).x < project([best[0], best[1], 0]).x ? corner : best);
    const edges = [
      (value: number, out: number): Vector => [value, nearY * (y + out), -z],
      (value: number, out: number): Vector => [nearX * (x + out), value, -z],
      (value: number, out: number): Vector => addVectors([leftCorner[0], leftCorner[1], value], this.camera.turnToSpace([-out, 0, 0])),
    ];
    context.textAlign = "center";
    context.textBaseline = "middle";
    edges.forEach((locateOnEdge, index) => {
      const axis = index as Axis;
      context.fillStyle = LABEL_COLOR;
      context.font = LABEL_FONT;
      for (const { value, label } of listTicks(this.ranges[axis], 5)) {
        const spot = project(locateOnEdge(this.placeInBox(value, axis), 0.11));
        context.fillText(label, spot.x, spot.y);
      }
      const nameSpot = project(locateOnEdge(0, 0.3));
      context.font = `italic ${LABEL_FONT.replace("11px", "13px")}`;
      context.fillText(this.plot.axes[axis] ?? "", nameSpot.x, nameSpot.y);
    });
    context.font = LABEL_FONT;
    context.textAlign = "left";
    context.fillStyle = TEXT_COLOR;
    for (const item of this.shapes) {
      if (item.shape !== "point" || !item.label) continue;
      const spot = project(this.placePointInBox(this.held?.name === item.label ? this.held.at : item.at));
      context.fillText(item.label, spot.x + 8, spot.y - 8);
    }
  }
}

/** Linear colors, for the lights. */
function createTints(values: Float32Array, scale: ColorScale): Float32Array {
  const tints = new Float32Array(values.length * 3);
  values.forEach((value, index) => tints.set(decodeColor(scale.getColor(Number.isNaN(value) ? 0 : value)), index * 3));
  return tints;
}

/** Equations keep the proportions of space. A height has its own unit, so its box is always the same. */
export function measureBox(plot: PlotDescription): Vector {
  const [x = 1, y = 1, z = 1] = plot.ranges.map(([start, end]) => end - start);
  if (plot.shape === "heights") return [x / Math.max(x, y), y / Math.max(x, y), 0.65];
  return scaleVector([x, y, z], 1 / Math.max(x, y, z));
}

function normalizeTriples(numbers: Float32Array): Float32Array {
  for (let index = 0; index + 2 < numbers.length; index += 3) {
    numbers.set(normalizeVector([numbers[index] ?? 0, numbers[index + 1] ?? 0, numbers[index + 2] ?? 0]), index);
  }
  return numbers;
}
