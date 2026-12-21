// Dragging a named point of a 3D drawing: it moves in the plane that faces the camera, and the
// notebook rewrites `a = [x, y, z]` and runs again. A drag that starts away from points turns the view.

import * as THREE from "three";

import type { SpacePoint } from "../engine/engine_client.ts";
import { chooseDragStep, writeSnappedNumber, type PointMove } from "../geometry/point_literal.ts";

/** How close to a point, in pixels, a press grabs it. */
const GRAB_DISTANCE_PX = 14;

/** What the drag needs from the plot. Box coordinates are those of the scene. */
export interface DraggedPicture {
  readonly camera: THREE.PerspectiveCamera;
  listMovablePoints(): { name: string; at: SpacePoint }[];
  placePointInBox(point: SpacePoint): THREE.Vector3;
  readFromBox(place: THREE.Vector3): SpacePoint;
  /** Shows the point there at once, before the notebook answers. */
  holdPoint(name: string, at: SpacePoint): void;
  movePoint(name: string, move: PointMove): void;
  releasePoint(): void;
}

export function listenToPointDrags(canvas: HTMLCanvasElement, picture: DraggedPicture): void {
  let drag: { name: string; plane: THREE.Plane; last: SpacePoint; step: number } | null = null;
  const readPointer = (event: PointerEvent) => {
    const bounds = canvas.getBoundingClientRect();
    return { x: event.clientX - bounds.left, y: event.clientY - bounds.top, width: bounds.width, height: bounds.height };
  };
  const project = (place: THREE.Vector3, width: number, height: number) => {
    const { x, y } = place.clone().project(picture.camera);
    return { x: ((x + 1) / 2) * width, y: ((1 - y) / 2) * height };
  };
  const findGrabbed = (event: PointerEvent) => {
    const pointer = readPointer(event);
    let best: { name: string; at: SpacePoint; distance: number } | null = null;
    for (const point of picture.listMovablePoints()) {
      const spot = project(picture.placePointInBox(point.at), pointer.width, pointer.height);
      const distance = Math.hypot(spot.x - pointer.x, spot.y - pointer.y);
      if (distance <= GRAB_DISTANCE_PX && (!best || distance < best.distance)) best = { ...point, distance };
    }
    return best;
  };
  /** Program units per pixel at the depth of a point, for snapping to round numbers. */
  const measureUnitsPerPixel = (at: SpacePoint, width: number, height: number) => {
    const place = picture.placePointInBox(at);
    const beside = place.clone().add(new THREE.Vector3(0.01, 0, 0).applyQuaternion(picture.camera.quaternion));
    const here = project(place, width, height);
    const there = project(beside, width, height);
    const units = Math.hypot(...picture.readFromBox(beside).map((value, axis) => value - at[axis]!));
    return units / Math.max(1e-6, Math.hypot(there.x - here.x, there.y - here.y));
  };

  // Before the listener of PlotCanvas, which turns the view.
  canvas.addEventListener("pointerdown", (event) => {
    const grabbed = event.button === 0 ? findGrabbed(event) : null;
    if (!grabbed) return;
    event.stopImmediatePropagation();
    canvas.setPointerCapture(event.pointerId);
    const facing = new THREE.Vector3(0, 0, -1).applyQuaternion(picture.camera.quaternion);
    const pointer = readPointer(event);
    drag = {
      name: grabbed.name,
      plane: new THREE.Plane().setFromNormalAndCoplanarPoint(facing, picture.placePointInBox(grabbed.at)),
      last: grabbed.at,
      step: chooseDragStep(measureUnitsPerPixel(grabbed.at, pointer.width, pointer.height)),
    };
  }, { capture: true });

  canvas.addEventListener("pointermove", (event) => {
    if (!drag) {
      canvas.style.cursor = event.buttons === 0 && findGrabbed(event) ? "grab" : "";
      return;
    }
    const pointer = readPointer(event);
    const caster = new THREE.Raycaster();
    caster.setFromCamera(new THREE.Vector2((pointer.x / pointer.width) * 2 - 1, 1 - (pointer.y / pointer.height) * 2), picture.camera);
    const place = caster.ray.intersectPlane(drag.plane, new THREE.Vector3());
    if (!place) return;
    const step = drag.step;
    const texts = picture.readFromBox(place).map((value) => writeSnappedNumber(value, step));
    const at = texts.map(Number) as SpacePoint;
    if (at.every((value, axis) => value === drag?.last[axis])) return;
    drag.last = at;
    picture.holdPoint(drag.name, at);
    picture.movePoint(drag.name, { x: texts[0] ?? null, y: texts[1] ?? null, z: texts[2] ?? null });
  });

  const endDrag = () => {
    if (!drag) return;
    drag = null;
    picture.releasePoint();
  };
  canvas.addEventListener("pointerup", endDrag);
  canvas.addEventListener("pointercancel", endDrag);
}
