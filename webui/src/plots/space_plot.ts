// Surfaces in a box that the person can turn.

import * as THREE from "three";

import { createElement } from "../shared/dom_helpers.ts";
import type { Mesh, PlotDescription, Range } from "../engine/engine_client.ts";
import { formatReading, listTicks } from "./axis_ticks.ts";
import { ColorScale } from "./color_scale.ts";
import { PlotCanvas } from "./plot_canvas.ts";
import { AXIS_COLOR, getItemColor, GRID_COLOR, LABEL_COLOR, LABEL_FONT, PANEL_COLOR } from "./plot_colors.ts";
import { createReadingRow, PlotTooltip } from "./plot_tooltip.ts";
import type { VolumeView } from "./volume_view.ts";

const HEIGHT = 460;
/** In a narrower picture the camera steps back, so that the labels on the sides stay inside. */
const NARROWEST_FIT = 1.15;
const FIRST_VIEW = { turn: -0.9, tilt: 0.42, distance: 5.7 };

/** Browsers allow only a few WebGL contexts, so every plot shares this one and copies its picture. */
let sharedRenderer: THREE.WebGLRenderer | null = null;

function getSharedRenderer(): THREE.WebGLRenderer {
  if (!sharedRenderer) {
    sharedRenderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
    sharedRenderer.setClearColor(PANEL_COLOR);
    sharedRenderer.localClippingEnabled = true;
  }
  return sharedRenderer;
}

export class SpacePlot {
  readonly canvas: PlotCanvas;
  readonly element: HTMLElement;
  private readonly message = createElement("div", { class: "plot-message", hidden: "" });
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.PerspectiveCamera(34, 1, 0.05, 100);
  private readonly light = new THREE.DirectionalLight("#ffffff", 2.1);
  /** From the side, so that the part away from the main light still shows its shape. */
  private readonly sideLight = new THREE.DirectionalLight("#ffffff", 0.7);
  /** Every edge of the box, with the corner signs of its ends. */
  private readonly edges: { line: THREE.LineSegments; ends: [THREE.Vector3, THREE.Vector3] }[] = [];
  private readonly ranges: [Range, Range, Range];
  /** Half the size of the box along each axis. The largest is 1. */
  private readonly halfSize: THREE.Vector3;
  private view = { ...FIRST_VIEW };
  private isStopped = false;
  private readonly surfaces: THREE.Mesh[] = [];
  /** What each surface shows, to read its values. */
  private meshes: Mesh[] = [];
  private readonly tooltip = new PlotTooltip();
  private readonly scale: ColorScale | null;
  /** The `t` of animated plots. */
  private time: number;
  private isLoading = false;
  private needsLoading = false;

  /** `loadMeshes` returns one mesh per surface, at a time `t`. A volume shows its values instead. */
  constructor(
    private readonly plot: PlotDescription,
    private readonly loadMeshes: (time: number) => Promise<Mesh[]>,
    private readonly volume: VolumeView | null = null,
  ) {
    this.scale = plot.colorRange ? new ColorScale(plot.colorRange) : null;
    const [x = [-1, 1], y = [-1, 1], z = [-1, 1]] = plot.ranges;
    this.time = plot.time?.[0] ?? 0;
    this.ranges = [x, y, z];
    this.halfSize = measureBox(plot);
    this.camera.up.set(0, 0, 1);
    this.scene.add(new THREE.AmbientLight("#ffffff", 0.8), this.light, this.sideLight, this.createFloor());
    this.addBoxEdges();
    if (volume) this.scene.add(volume.box);
    this.canvas = new PlotCanvas(`3D plot of ${plot.items.map((item) => item.text).join(", ")}`, HEIGHT, {
      drawPlot: (context, width, height) => this.drawPlot(context, width, height),
      moveView: (moveX, moveY) => this.turnView(moveX, moveY),
      zoomView: (factor) => this.zoomView(factor),
      resetView: () => this.resetView(),
    });
    this.element = createElement("div", { class: "plot-stage" }, this.canvas.element, this.tooltip.element, this.message);
    if (this.scale) {
      this.canvas.element.addEventListener("pointermove", (event) => this.readPointer(event));
      this.canvas.element.addEventListener("pointerleave", () => this.tooltip.hideTooltip());
    }
    void this.loadSurfaces();
  }

  stopPlot(): void {
    this.isStopped = true;
    this.canvas.stopCanvas();
    this.volume?.disposeTextures();
    this.scene.traverse((object) => {
      if (object instanceof THREE.Mesh || object instanceof THREE.LineSegments) {
        (object.geometry as THREE.BufferGeometry).dispose();
        (object.material as THREE.Material).dispose();
      }
    });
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
        if (!this.volume && meshes.every((mesh) => mesh.triangles.length === 0)) this.showMessage("Nothing to show in these ranges");
      }
    } catch (error) {
      if (!this.isStopped) this.showMessage(error instanceof Error ? error.message : String(error));
    } finally {
      this.isLoading = false;
    }
  }

  /** The first mesh of an item adds a surface. The next ones, of an animation, replace its points. */
  private replaceSurface(mesh: Mesh, index: number): void {
    const surface = this.surfaces[index];
    if (!surface) {
      const created = this.createSurface(mesh, index);
      this.surfaces[index] = created;
      this.scene.add(created);
      return;
    }
    surface.geometry.dispose();
    surface.geometry = this.createGeometry(mesh);
  }

  private showMessage(text: string): void {
    this.message.textContent = text;
    this.message.hidden = false;
  }

  /** From the numbers of the program to the box around the origin. */
  private placeInBox(value: number, axis: 0 | 1 | 2): number {
    const [start, end] = this.ranges[axis];
    return (((value - start) / (end - start)) * 2 - 1) * this.halfSize.getComponent(axis);
  }

  private createGeometry(mesh: Mesh): THREE.BufferGeometry {
    const axes = [0, 1, 2] as const;
    const scale = axes.map((axis) => (2 * this.halfSize.getComponent(axis)) / (this.ranges[axis][1] - this.ranges[axis][0]));
    const positions = mesh.positions.map((value, part) => this.placeInBox(value, axes[(part % 3) as 0 | 1 | 2]));
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    // Stretching an axis flattens the normals along it. The shader normalizes them.
    geometry.setAttribute("normal", new THREE.BufferAttribute(mesh.normals.map((value, part) => value / (scale[part % 3] ?? 1)), 3));
    normalizeVectors(geometry.getAttribute("normal") as THREE.BufferAttribute);
    if (this.scale && mesh.values.length > 0) geometry.setAttribute("color", createVertexColors(mesh.values, this.scale));
    geometry.setIndex(new THREE.BufferAttribute(mesh.triangles, 1));
    return geometry;
  }

  private createSurface(mesh: Mesh, index: number): THREE.Mesh {
    const axes = [0, 1, 2] as const;
    const geometry = this.createGeometry(mesh);
    const shared = {
      color: this.scale ? "#ffffff" : getItemColor(index),
      vertexColors: this.scale !== null,
      side: THREE.DoubleSide,
      clippingPlanes: axes.flatMap((axis) => [-1, 1].map((sign) =>
        new THREE.Plane(new THREE.Vector3().setComponent(axis, sign), this.halfSize.getComponent(axis) + 1e-4))),
    };
    const material = new THREE.MeshPhongMaterial({ ...shared, specular: this.scale ? "#111111" : "#333333", shininess: 35 });
    return new THREE.Mesh(geometry, material);
  }

  /** Shows the place and the value under the pointer. */
  private readPointer(event: PointerEvent): void {
    const { width, height } = this.canvas;
    const caster = new THREE.Raycaster();
    caster.setFromCamera(new THREE.Vector2((event.offsetX / width) * 2 - 1, 1 - (event.offsetY / height) * 2), this.camera);
    const found = event.buttons !== 0 ? null : this.volume ? this.volume.readRay(caster.ray) : this.readSurface(caster);
    if (!found) return this.tooltip.hideTooltip();
    const rows = this.plot.axes.map((name, index) => {
      const axis = index as 0 | 1 | 2;
      const [start, end] = this.ranges[axis];
      const place = start + ((end - start) * (found.point.getComponent(axis) / this.halfSize.getComponent(axis) + 1)) / 2;
      return createReadingRow(null, name, formatReading(Number(place.toPrecision(3))));
    });
    rows.push(createReadingRow(`rgb(${this.scale?.getColor(found.value).join(" ")})`, "value", formatReading(Number(found.value.toPrecision(4)))));
    this.tooltip.showRows(rows, event.offsetX, event.offsetY, width, height);
  }

  /** The value of the nearest surface, between the corners of its triangle. */
  private readSurface(caster: THREE.Raycaster): { point: THREE.Vector3; value: number } | null {
    const isInBox = ({ point }: THREE.Intersection) => ([0, 1, 2] as const).every((axis) =>
      Math.abs(point.getComponent(axis)) <= this.halfSize.getComponent(axis) + 1e-3);
    const hit = caster.intersectObjects(this.surfaces).find(isInBox);
    const values = hit && this.meshes[this.surfaces.indexOf(hit.object as THREE.Mesh)]?.values;
    if (!hit?.face || !hit.barycoord || !values) return null;
    const { face: { a, b, c }, barycoord: { x, y, z } } = hit;
    return { point: hit.point, value: (values[a] ?? NaN) * x + (values[b] ?? NaN) * y + (values[c] ?? NaN) * z };
  }

  private createFloor(): THREE.LineSegments {
    const { x, y, z } = this.halfSize;
    const points: number[] = [];
    for (const { value } of listTicks(this.ranges[0], 6)) points.push(this.placeInBox(value, 0), -y, -z, this.placeInBox(value, 0), y, -z);
    for (const { value } of listTicks(this.ranges[1], 6)) points.push(-x, this.placeInBox(value, 1), -z, x, this.placeInBox(value, 1), -z);
    return createLines(points, GRID_COLOR);
  }

  private addBoxEdges(): void {
    for (const axis of [0, 1, 2]) {
      for (const a of [-1, 1]) {
        for (const b of [-1, 1]) {
          const signs = [a, b];
          signs.splice(axis, 0, -1);
          const start = new THREE.Vector3().fromArray(signs);
          const end = start.clone().setComponent(axis, 1);
          const line = createLines([start, end].flatMap((corner) => corner.clone().multiply(this.halfSize).toArray()), AXIS_COLOR);
          this.edges.push({ line, ends: [start, end] });
          this.scene.add(line);
        }
      }
    }
  }

  /** The three edges of the nearest corner would cross the surface. */
  private hideNearestEdges(): void {
    const eye = this.camera.position;
    const nearest = new THREE.Vector3(Math.sign(eye.x) || 1, Math.sign(eye.y) || 1, Math.sign(eye.z) || 1);
    for (const { line, ends } of this.edges) line.visible = !ends.some((end) => end.equals(nearest));
  }

  private drawPlot(context: CanvasRenderingContext2D, width: number, height: number): void {
    const { turn, tilt, distance } = this.view;
    this.camera.position.set(Math.cos(tilt) * Math.cos(turn), Math.cos(tilt) * Math.sin(turn), Math.sin(tilt)).multiplyScalar(distance * Math.max(1, NARROWEST_FIT / (width / height)));
    // A little below the center, where the labels need room.
    this.camera.lookAt(0, 0, -0.14);
    this.camera.aspect = width / height;
    this.camera.updateProjectionMatrix();
    this.camera.updateMatrixWorld();
    // The light follows the camera, a little from the upper left, so the visible side is never dark.
    this.light.position.copy(new THREE.Vector3(-1.2, 1.6, 2).applyQuaternion(this.camera.quaternion));
    this.sideLight.position.copy(new THREE.Vector3(2.5, -1, 0.4).applyQuaternion(this.camera.quaternion));
    this.volume?.followCamera(this.camera);
    this.hideNearestEdges();
    const renderer = getSharedRenderer();
    renderer.setPixelRatio(devicePixelRatio);
    renderer.setSize(width, height, false);
    renderer.render(this.scene, this.camera);
    context.drawImage(renderer.domElement, 0, 0, width, height);
    this.drawLabels(context, width, height);
  }

  /** Numbers go along the edges that border the picture, so they stay off the surface. */
  private drawLabels(context: CanvasRenderingContext2D, width: number, height: number): void {
    const { x, y, z } = this.halfSize;
    const eye = this.camera.position;
    const nearX = Math.sign(eye.x) || 1;
    const nearY = Math.sign(eye.y) || 1;
    const project = (point: THREE.Vector3) => {
      const { x: across, y: up } = point.project(this.camera);
      return { x: ((across + 1) / 2) * width, y: ((1 - up) / 2) * height };
    };
    const corners = [[-x, -y], [-x, y], [x, -y], [x, y]] as const;
    const leftCorner = corners.reduce((best, corner) =>
      project(new THREE.Vector3(corner[0], corner[1], 0)).x < project(new THREE.Vector3(best[0], best[1], 0)).x ? corner : best);
    const edges = [
      (value: number, out: number) => new THREE.Vector3(value, nearY * (y + out), -z),
      (value: number, out: number) => new THREE.Vector3(nearX * (x + out), value, -z),
      (value: number, out: number) => new THREE.Vector3(leftCorner[0], leftCorner[1], value).add(
        new THREE.Vector3(-1, 0, 0).applyQuaternion(this.camera.quaternion).multiplyScalar(out)),
    ];
    context.textAlign = "center";
    context.textBaseline = "middle";
    edges.forEach((locateOnEdge, index) => {
      const axis = index as 0 | 1 | 2;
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
  }
}

function createVertexColors(values: Float32Array, scale: ColorScale): THREE.BufferAttribute {
  const colors = new Float32Array(values.length * 3);
  const color = new THREE.Color();
  values.forEach((value, index) => {
    const [red, green, blue] = scale.getColor(Number.isNaN(value) ? 0 : value);
    color.setRGB(red / 255, green / 255, blue / 255, THREE.SRGBColorSpace).toArray(colors, index * 3);
  });
  return new THREE.BufferAttribute(colors, 3);
}

function createLines(points: number[], color: string): THREE.LineSegments {
  const geometry = new THREE.BufferGeometry().setAttribute("position", new THREE.Float32BufferAttribute(points, 3));
  return new THREE.LineSegments(geometry, new THREE.LineBasicMaterial({ color }));
}

/** Equations keep the proportions of space. A height has its own unit, so its box is always the same. */
export function measureBox(plot: PlotDescription): THREE.Vector3 {
  const sizes = plot.ranges.map(([start, end]) => end - start);
  const [x = 1, y = 1, z = 1] = sizes;
  if (plot.shape === "heights") return new THREE.Vector3(x, y, 0).divideScalar(Math.max(x, y)).setZ(0.65);
  return new THREE.Vector3(x, y, z).divideScalar(Math.max(x, y, z));
}

function normalizeVectors(vectors: THREE.BufferAttribute): void {
  const vector = new THREE.Vector3();
  for (let index = 0; index < vectors.count; index += 1) {
    vector.fromBufferAttribute(vectors, index).normalize();
    vectors.setXYZ(index, vector.x, vector.y, vector.z);
  }
}
