import assert from "node:assert/strict";
import { test } from "node:test";

import { findBoxEntry, findNearestTriangle, intersectPlane, SpaceCamera, type Vector } from "../../src/plots/space_math.ts";

function assertNear(found: readonly number[], expected: readonly number[], message?: string): void {
  assert.equal(found.length, expected.length, message);
  found.forEach((value, index) => assert.ok(Math.abs(value - expected[index]!) < 1e-5, `${message ?? ""} ${found} is not ${expected}`));
}

function createCamera(): SpaceCamera {
  const camera = new SpaceCamera(34);
  camera.placeCamera([3, -4, 2], [0, 0, -0.14], 1.6);
  return camera;
}

test("the camera looks at its target, with z up", () => {
  const camera = createCamera();
  assertNear(Object.values(camera.projectPoint([0, 0, -0.14])), [0, 0]);
  assert.ok(camera.projectPoint([0, 0, 0.5]).y > 0);
});

test("a ray goes back to the point that the camera projects", () => {
  const camera = createCamera();
  const point: Vector = [0.4, -0.7, 0.3];
  const { x, y } = camera.projectPoint(point);
  assertNear(intersectPlane(camera.castRay(x, y), point, [0, 0, 1])!, point);
});

test("the matrix of the shaders projects as the camera does", () => {
  const camera = createCamera();
  const matrix = camera.createMatrix();
  const point = [0.4, -0.7, 0.3, 1];
  const [x = 0, y = 0, z = 0, w = 0] = [0, 1, 2, 3].map((row) => point.reduce((total, part, column) => total + part * matrix[column * 4 + row]!, 0));
  const spot = camera.projectPoint([0.4, -0.7, 0.3]);
  assertNear([x / w, y / w], [spot.x, spot.y]);
  assert.ok(Math.abs(z / w) < 1, "between the near and far planes");
});

test("a ray enters the box, starts inside it, or misses it", () => {
  const halfSize: Vector = [1, 0.5, 1];
  assert.equal(findBoxEntry({ origin: [0, -3, 0], direction: [0, 1, 0] }, halfSize), 2.5);
  assert.equal(findBoxEntry({ origin: [0, 0, 0], direction: [0, 1, 0] }, halfSize), 0);
  assert.equal(findBoxEntry({ origin: [2, -3, 0], direction: [0, 1, 0] }, halfSize), null);
  assert.equal(findBoxEntry({ origin: [0, -3, 0], direction: [0, -1, 0] }, halfSize), null);
});

test("a ray finds the nearest triangle inside the box, and the weights of its corners", () => {
  // The same triangle at three heights. The highest is outside the box.
  const positions = new Float32Array([-0.5, 2, 0.5].flatMap((z) => [0, 0, z, 1, 0, z, 0, 1, z]));
  const triangles = new Uint32Array([0, 1, 2, 3, 4, 5, 6, 7, 8]);
  const hit = findNearestTriangle({ origin: [0.25, 0.5, 5], direction: [0, 0, -1] }, positions, triangles, [1, 1, 1])!;
  assertNear(hit.point, [0.25, 0.5, 0.5]);
  assertNear(hit.corners, [6, 7, 8]);
  assertNear(hit.weights, [0.25, 0.25, 0.5]);
  assert.equal(findNearestTriangle({ origin: [0.9, 0.9, 5], direction: [0, 0, -1] }, positions, triangles, [1, 1, 1]), null);
});
