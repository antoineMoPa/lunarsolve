// Points and segments of draw(...) with 3 coordinates, in the box of a 3D plot.

import type { FormulaText, PlotDescription, Range, SpaceItem, SpacePoint } from "../engine/engine_client.ts";
import { getItemColor } from "./plot_colors.ts";
import { addVectors, multiplyCross, normalizeVector, scaleVector, subtractVectors, type Vector } from "./space_math.ts";
import type { SurfaceItem } from "./space_renderer.ts";

/** In box units: the box is 2 wide along its longest axis. */
const POINT_RADIUS = 0.028;
const SEGMENT_RADIUS = 0.012;
/** Around the balls and the rods, and from pole to pole of the balls. */
const BALL_SIDES = 20;
const BALL_LAYERS = 14;
const ROD_SIDES = 16;

/** The ranges of the box around the shapes, a little larger. An axis where all shapes are flat gets some depth. */
export function measureShapeRanges(items: SpaceItem[]): [Range, Range, Range] {
  const points = items.flatMap((item) => (item.shape === "point" ? [item.at] : [item.from, item.to]));
  const ranges = ([0, 1, 2] as const).map((axis) => {
    const values = points.map((point) => point[axis]);
    return [Math.min(...values), Math.max(...values)] as Range;
  });
  const largest = Math.max(1, ...ranges.map(([start, end]) => end - start));
  return ranges.map(([start, end]) => {
    const margin = Math.max(0.08 * largest, (0.4 * largest - (end - start)) / 2);
    return [start - margin, end + margin];
  }) as [Range, Range, Range];
}

/** The shapes as balls and rods: one surface per argument of draw, in its color. */
export function createSpaceShapes(items: SpaceItem[], placeInBox: (point: SpacePoint) => Vector): SurfaceItem[] {
  const builders = new Map<number, SurfaceBuilder>();
  for (const item of items) {
    const builder = builders.get(item.group) ?? new SurfaceBuilder();
    builders.set(item.group, builder);
    if (item.shape === "point") builder.addBall(placeInBox(item.at));
    else builder.addRod(placeInBox(item.from), placeInBox(item.to));
  }
  return [...builders].map(([group, builder]) => builder.createSurface(getItemColor(group)));
}

class SurfaceBuilder {
  private readonly positions: number[] = [];
  private readonly normals: number[] = [];
  private readonly triangles: number[] = [];

  addBall(center: Vector): void {
    this.addLayers(BALL_LAYERS, BALL_SIDES, (layer, turn) => {
      const tilt = layer * Math.PI;
      const normal: Vector = [Math.sin(tilt) * Math.cos(turn), Math.sin(tilt) * Math.sin(turn), Math.cos(tilt)];
      return { position: addVectors(center, scaleVector(normal, POINT_RADIUS)), normal };
    });
  }

  /** A closed cylinder. */
  addRod(from: Vector, to: Vector): void {
    const forward = normalizeVector(subtractVectors(to, from));
    // Any direction across the rod will do, away from its own.
    const across = normalizeVector(multiplyCross(forward, Math.abs(forward[2]) < 0.9 ? [0, 0, 1] : [1, 0, 0]));
    const beside = multiplyCross(forward, across);
    const findSide = (turn: number) => addVectors(scaleVector(across, Math.cos(turn)), scaleVector(beside, Math.sin(turn)));
    this.addLayers(1, ROD_SIDES, (layer, turn) => {
      const normal = findSide(turn);
      return { position: addVectors(layer === 0 ? to : from, scaleVector(normal, SEGMENT_RADIUS)), normal };
    });
    this.addLayers(1, ROD_SIDES, (layer, turn) =>
      ({ position: addVectors(to, scaleVector(findSide(turn), layer * SEGMENT_RADIUS)), normal: forward }));
    this.addLayers(1, ROD_SIDES, (layer, turn) =>
      ({ position: addVectors(from, scaleVector(findSide(turn), (1 - layer) * SEGMENT_RADIUS)), normal: scaleVector(forward, -1) }));
  }

  createSurface(color: string): SurfaceItem {
    return {
      positions: new Float32Array(this.positions), normals: new Float32Array(this.normals), tints: null,
      triangles: new Uint32Array(this.triangles), color, shine: "#333333", clip: null,
    };
  }

  /** A sheet wrapped around an axis: `locate` gets the layer, from 0 at the top to 1, and the angle. */
  private addLayers(layers: number, sides: number, locate: (layer: number, turn: number) => { position: Vector; normal: Vector }): void {
    const start = this.positions.length / 3;
    for (let layer = 0; layer <= layers; layer += 1) {
      for (let side = 0; side <= sides; side += 1) {
        const { position, normal } = locate(layer / layers, (side / sides) * 2 * Math.PI);
        this.positions.push(...position);
        this.normals.push(...normal);
      }
    }
    for (let layer = 0; layer < layers; layer += 1) {
      for (let side = 0; side < sides; side += 1) {
        const above = start + layer * (sides + 1) + side;
        const below = above + sides + 1;
        this.triangles.push(above, below, above + 1, above + 1, below, below + 1);
      }
    }
  }
}

/** A 3D plot with no surfaces, for the shapes. Its legend has one entry per argument of draw, in its color. */
export function describeShapePlot(items: SpaceItem[]): PlotDescription {
  const groups = Math.max(0, ...items.map((item) => item.group)) + 1;
  const legend: FormulaText[] = Array.from({ length: groups }, (_, group) => {
    const own = items.filter((item) => item.group === group);
    const named = own.find((item) => item.text !== "") ?? own.find((item) => item.label);
    if (named?.text) return { text: named.text, latex: named.latex };
    const text = named?.label ?? (own.length === 1 ? "point" : "points");
    return { text, latex: `\\text{${text}}` };
  });
  return { kind: "plot", id: -1, shape: "surfaces", axes: ["x", "y", "z"], ranges: measureShapeRanges(items), items: legend };
}
