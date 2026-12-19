// Which part of the plane a picture shows first, and where lines leave it.

import type { GeometryItem, PlanePoint, Range } from "../engine/engine_client.ts";

export interface Bounds { x: Range; y: Range }

const MARGIN = 0.12;
/** Half the width of a picture that has no size of its own, like a single point. */
const EMPTY_HALF_SIZE = 2;
/** Lines that pass further than this many picture sizes away stay out of the first view. */
const FAR_LINE = 4;

/** Everything that has an end fits. Lines only have to pass through the view. */
export function fitPicture(items: GeometryItem[]): Bounds {
  const points = items.flatMap(listExtremePoints).filter(([x, y]) => Number.isFinite(x) && Number.isFinite(y));
  const lines = items.filter((item) => item.shape === "line");
  if (points.length === 0) points.push(...findLineCrossings(lines));
  const bounds = points.length > 0 ? surroundPoints(points) : { x: [0, 0] as Range, y: [0, 0] as Range };
  const center: PlanePoint = [(bounds.x[0] + bounds.x[1]) / 2, (bounds.y[0] + bounds.y[1]) / 2];
  const size = Math.max(bounds.x[1] - bounds.x[0], bounds.y[1] - bounds.y[0]);
  const nearest = lines.map((line) => projectOnLine(center, line)).filter(([x, y]) => {
    const distance = Math.hypot(x - center[0], y - center[1]);
    return Number.isFinite(distance) && (size === 0 || distance <= FAR_LINE * size);
  });
  const fitted = surroundPoints([[bounds.x[0], bounds.y[0]], [bounds.x[1], bounds.y[1]], ...nearest]);
  // A curve has no known size, so it gets room around the rest.
  const room = items.some((item) => item.shape === "curve") ? 0.75 : MARGIN;
  return addMargin(fitted, room);
}

function listExtremePoints(item: GeometryItem): PlanePoint[] {
  switch (item.shape) {
    case "point": return [item.at];
    case "segment": return [item.from, item.to];
    case "ray": return [item.from, item.through];
    case "polygon": return item.points;
    case "circle": {
      const { center: [x, y], radius } = item;
      return [[x - radius, y - radius], [x + radius, y + radius]];
    }
    default: return [];
  }
}

function surroundPoints(points: PlanePoint[]): Bounds {
  const bounds: Bounds = { x: [Infinity, -Infinity], y: [Infinity, -Infinity] };
  for (const [x, y] of points) {
    bounds.x = [Math.min(bounds.x[0], x), Math.max(bounds.x[1], x)];
    bounds.y = [Math.min(bounds.y[0], y), Math.max(bounds.y[1], y)];
  }
  return bounds;
}

function addMargin({ x, y }: Bounds, share: number): Bounds {
  const size = Math.max(x[1] - x[0], y[1] - y[0]);
  // Far from 0, a small view would be beyond the precision of numbers.
  const margin = size > 0 ? size * share : Math.max(EMPTY_HALF_SIZE, 1e-9 * Math.max(Math.abs(x[0]), Math.abs(y[0])));
  return { x: [x[0] - margin, x[1] + margin], y: [y[0] - margin, y[1] + margin] };
}

interface LineEquation { a: number; b: number; c: number }

function projectOnLine([x, y]: PlanePoint, { a, b, c }: LineEquation): PlanePoint {
  const distance = (a * x + b * y + c) / (a * a + b * b);
  return [x - a * distance, y - b * distance];
}

function findLineCrossings(lines: LineEquation[]): PlanePoint[] {
  return lines.flatMap((first, index) => lines.slice(index + 1).flatMap((second): PlanePoint[] => {
    const turn = first.a * second.b - second.a * first.b;
    const isParallel = Math.abs(turn) <= 1e-12 * Math.hypot(first.a, first.b) * Math.hypot(second.a, second.b);
    return isParallel ? [] : [[(first.b * second.c - second.b * first.c) / turn, (second.a * first.c - first.a * second.c) / turn]];
  }));
}

/** The part of a straight item inside the bounds, or null. */
export function clipStraightItem(item: GeometryItem, bounds: Bounds): [PlanePoint, PlanePoint] | null {
  if (item.shape === "segment") return clipStraight(item.from, item.to, 0, 1, bounds);
  if (item.shape === "ray") return clipStraight(item.from, item.through, 0, Infinity, bounds);
  if (item.shape !== "line") return null;
  const center: PlanePoint = [(bounds.x[0] + bounds.x[1]) / 2, (bounds.y[0] + bounds.y[1]) / 2];
  const [x, y] = projectOnLine(center, item);
  // A direction of the size of the view keeps the steps below near 1.
  const scale = Math.max(bounds.x[1] - bounds.x[0], bounds.y[1] - bounds.y[0]) / Math.hypot(item.a, item.b);
  return clipStraight([x, y], [x - item.b * scale, y + item.a * scale], -Infinity, Infinity, bounds);
}

/** Keeps the points start + t*(through - start) that are inside, for t from `first` to `last` (Liang-Barsky). */
function clipStraight(start: PlanePoint, through: PlanePoint, first: number, last: number, bounds: Bounds): [PlanePoint, PlanePoint] | null {
  const ranges = [bounds.x, bounds.y];
  for (const axis of [0, 1] as const) {
    const direction = through[axis] - start[axis];
    const [low, high] = ranges[axis]!;
    if (direction === 0) {
      if (start[axis] < low || start[axis] > high) return null;
      continue;
    }
    const atLow = (low - start[axis]) / direction;
    const atHigh = (high - start[axis]) / direction;
    first = Math.max(first, Math.min(atLow, atHigh));
    last = Math.min(last, Math.max(atLow, atHigh));
  }
  // The comparison is false for NaN too, and a line without direction has no end.
  if (!(first <= last) || !Number.isFinite(first) || !Number.isFinite(last)) return null;
  const locate = (t: number): PlanePoint => [start[0] + t * (through[0] - start[0]), start[1] + t * (through[1] - start[1])];
  return [locate(first), locate(last)];
}
