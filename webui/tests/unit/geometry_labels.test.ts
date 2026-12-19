import assert from "node:assert/strict";
import { test } from "node:test";

import { placeLabels } from "../../src/geometry/label_placement.ts";

const size = { width: 400, height: 300 };

test("keeps names of close points apart", () => {
  const labels = [{ name: "g", x: 200, y: 150, width: 8 }, { name: "h", x: 206, y: 150, width: 8 }];
  const [g, h] = placeLabels(labels, labels, [], size, new Map());
  assert.ok(g && h && (Math.abs(g.left - h.left) >= 8 || Math.abs(g.middle - h.middle) >= 14), JSON.stringify([g, h]));
});

test("stays off lines and inside the picture", () => {
  const point = { name: "a", x: 396, y: 150, width: 8 };
  const [label] = placeLabels([point], [point], [[396, 0, 396, 300], [0, 150, 400, 150]], size, new Map());
  assert.ok(label && label.left + 8 < 396 && Math.abs(label.middle - 150) > 7, JSON.stringify(label));
});
