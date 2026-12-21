// Points and segments of draw(...) with 3 coordinates, in the box of a 3D plot.

import * as THREE from "three";

import type { FormulaText, PlotDescription, Range, SpaceItem, SpacePoint } from "../engine/engine_client.ts";
import { getItemColor } from "./plot_colors.ts";

/** In box units: the box is 2 wide along its longest axis. */
const POINT_RADIUS = 0.028;
const SEGMENT_RADIUS = 0.012;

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

/** The shapes as balls and rods, colored by the argument of draw they come from. */
export function createSpaceShapes(items: SpaceItem[], placeInBox: (point: SpacePoint) => THREE.Vector3): THREE.Group {
  const group = new THREE.Group();
  const materials = new Map<number, THREE.Material>();
  const getMaterial = (index: number) => {
    const found = materials.get(index) ?? new THREE.MeshPhongMaterial({ color: getItemColor(index), specular: "#333333", shininess: 35 });
    materials.set(index, found);
    return found;
  };
  const ball = new THREE.SphereGeometry(POINT_RADIUS, 20, 14);
  const rod = new THREE.CylinderGeometry(SEGMENT_RADIUS, SEGMENT_RADIUS, 1, 16);
  for (const item of items) {
    if (item.shape === "point") {
      const mesh = new THREE.Mesh(ball, getMaterial(item.group));
      mesh.position.copy(placeInBox(item.at));
      group.add(mesh);
      continue;
    }
    const from = placeInBox(item.from);
    const direction = placeInBox(item.to).sub(from);
    const mesh = new THREE.Mesh(rod, getMaterial(item.group));
    mesh.position.copy(from).addScaledVector(direction, 0.5);
    mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), direction.clone().normalize());
    mesh.scale.set(1, direction.length(), 1);
    group.add(mesh);
  }
  return group;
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
