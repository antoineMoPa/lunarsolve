// The vectors, the camera and the rays of 3D plots. The box of a plot is around the origin, z goes up.

export type Vector = readonly [x: number, y: number, z: number];
export type Axis = 0 | 1 | 2;
export const AXES = [0, 1, 2] as const;

export interface Ray { origin: Vector; /** Of length 1. */ direction: Vector }

export function addVectors(left: Vector, right: Vector): Vector {
  return [left[0] + right[0], left[1] + right[1], left[2] + right[2]];
}

export function subtractVectors(left: Vector, right: Vector): Vector {
  return [left[0] - right[0], left[1] - right[1], left[2] - right[2]];
}

export function scaleVector(vector: Vector, factor: number): Vector {
  return [vector[0] * factor, vector[1] * factor, vector[2] * factor];
}

export function multiplyDot(left: Vector, right: Vector): number {
  return left[0] * right[0] + left[1] * right[1] + left[2] * right[2];
}

export function multiplyCross(left: Vector, right: Vector): Vector {
  return [
    left[1] * right[2] - left[2] * right[1],
    left[2] * right[0] - left[0] * right[2],
    left[0] * right[1] - left[1] * right[0],
  ];
}

/** A vector of length 0 stays as it is. */
export function normalizeVector(vector: Vector): Vector {
  return scaleVector(vector, 1 / (Math.hypot(...vector) || 1));
}

export function replaceAxis(vector: Vector, axis: Axis, value: number): Vector {
  return [axis === 0 ? value : vector[0], axis === 1 ? value : vector[1], axis === 2 ? value : vector[2]];
}

export function locateOnRay(ray: Ray, depth: number): Vector {
  return addVectors(ray.origin, scaleVector(ray.direction, depth));
}

export function isInsideBox(point: Vector, halfSize: Vector, margin = 0): boolean {
  return AXES.every((axis) => Math.abs(point[axis]) <= halfSize[axis] + margin);
}

/** How far along the ray the box starts: 0 from inside it, null when the ray misses it. */
export function findBoxEntry(ray: Ray, halfSize: Vector): number | null {
  let [start, end] = [0, Infinity];
  for (const axis of AXES) {
    const [origin, direction] = [ray.origin[axis], ray.direction[axis]];
    if (direction === 0) {
      if (Math.abs(origin) > halfSize[axis]) return null;
      continue;
    }
    const near = (-Math.sign(direction) * halfSize[axis] - origin) / direction;
    const far = (Math.sign(direction) * halfSize[axis] - origin) / direction;
    start = Math.max(start, near);
    end = Math.min(end, far);
  }
  return start <= end ? start : null;
}

/** Where the ray meets the plane through `point`. */
export function intersectPlane(ray: Ray, point: Vector, normal: Vector): Vector | null {
  const slope = multiplyDot(ray.direction, normal);
  if (slope === 0) return null;
  const depth = multiplyDot(subtractVectors(point, ray.origin), normal) / slope;
  return depth >= 0 ? locateOnRay(ray, depth) : null;
}

/** A place on a triangle: the numbers of its corners, and how much each one weighs there. */
export interface TriangleHit { point: Vector; depth: number; corners: Vector; weights: Vector }

/** The nearest place inside the box where the ray meets a triangle, from either side. */
export function findNearestTriangle(ray: Ray, positions: Float32Array, triangles: Uint32Array, halfSize: Vector): TriangleHit | null {
  const readPosition = (corner: number): Vector =>
    [positions[corner * 3] ?? NaN, positions[corner * 3 + 1] ?? NaN, positions[corner * 3 + 2] ?? NaN];
  let nearest: TriangleHit | null = null;
  for (let index = 0; index + 2 < triangles.length; index += 3) {
    const corners: Vector = [triangles[index] ?? 0, triangles[index + 1] ?? 0, triangles[index + 2] ?? 0];
    const first = readPosition(corners[0]);
    const along = subtractVectors(readPosition(corners[1]), first);
    const across = subtractVectors(readPosition(corners[2]), first);
    const side = multiplyCross(ray.direction, across);
    const size = multiplyDot(along, side);
    if (size === 0) continue;
    const reach = subtractVectors(ray.origin, first);
    const second = multiplyDot(reach, side) / size;
    if (!(second >= 0 && second <= 1)) continue;
    const turned = multiplyCross(reach, along);
    const third = multiplyDot(ray.direction, turned) / size;
    if (!(third >= 0 && second + third <= 1)) continue;
    const depth = multiplyDot(across, turned) / size;
    if (!(depth >= 0) || (nearest && depth >= nearest.depth)) continue;
    const point = locateOnRay(ray, depth);
    if (isInsideBox(point, halfSize, 1e-3)) nearest = { point, depth, corners, weights: [1 - second - third, second, third] };
  }
  return nearest;
}

const UP: Vector = [0, 0, 1];
const NEAR = 0.05;
const FAR = 100;

/** A camera with perspective. On the picture, x and y go from -1 to 1, to the right and up. */
export class SpaceCamera {
  eye: Vector = [1, 0, 0];
  /** The directions of the picture in space. */
  private right: Vector = [0, 1, 0];
  private up: Vector = UP;
  private forward: Vector = [-1, 0, 0];
  private aspect = 1;
  /** Half the height of the picture, at a distance of 1. */
  private readonly reach: number;

  constructor(heightInDegrees: number) {
    this.reach = Math.tan((heightInDegrees * Math.PI) / 360);
  }

  /** The aspect is the width of the picture over its height. */
  placeCamera(eye: Vector, target: Vector, aspect: number): void {
    this.eye = eye;
    this.aspect = aspect;
    this.forward = normalizeVector(subtractVectors(target, eye));
    this.right = normalizeVector(multiplyCross(this.forward, UP));
    this.up = multiplyCross(this.right, this.forward);
  }

  /** From the directions of the picture (right, up, toward the person) to those of space. */
  turnToSpace([right, up, toward]: Vector): Vector {
    return addVectors(addVectors(scaleVector(this.right, right), scaleVector(this.up, up)), scaleVector(this.forward, -toward));
  }

  projectPoint(point: Vector): { x: number; y: number } {
    const offset = subtractVectors(point, this.eye);
    const height = multiplyDot(offset, this.forward) * this.reach;
    return { x: multiplyDot(offset, this.right) / (height * this.aspect), y: multiplyDot(offset, this.up) / height };
  }

  castRay(x: number, y: number): Ray {
    return { origin: this.eye, direction: normalizeVector(this.turnToSpace([x * this.reach * this.aspect, y * this.reach, -1])) };
  }

  /** From space to the clip space of WebGL, column by column. */
  createMatrix(): Float32Array {
    const depthScale = (FAR + NEAR) / (FAR - NEAR);
    const rows = [
      scaleVector(this.right, 1 / (this.reach * this.aspect)),
      scaleVector(this.up, 1 / this.reach),
      scaleVector(this.forward, depthScale),
      this.forward,
    ] as const;
    const offsets = rows.map((row) => -multiplyDot(row, this.eye));
    offsets[2] = (offsets[2] ?? 0) - (2 * FAR * NEAR) / (FAR - NEAR);
    return new Float32Array([...AXES.flatMap((axis) => rows.map((row) => row[axis])), ...offsets]);
  }
}
