// Finds a free place next to each point for its name.

/** In pixels. */
export interface LabelledPoint { name: string; x: number; y: number; width: number }
export interface PlacedLabel { name: string; left: number; middle: number }
/** x1, y1, x2, y2 */
export type Stroke = [number, number, number, number];

interface Box { left: number; top: number; right: number; bottom: number }

const LABEL_HEIGHT = 14;
const DISTANCE = 15;
const DIRECTIONS = [-45, 45, -135, 135, -90, 90, 0, 180].map((degrees) => (degrees * Math.PI) / 180);

/** `lastDirections` keeps the choice of each name, so that labels do not jump while a point moves. */
export function placeLabels(labels: LabelledPoint[], points: { x: number; y: number }[], strokes: Stroke[], size: { width: number; height: number }, lastDirections: Map<string, number>): PlacedLabel[] {
  const taken: Box[] = [];
  return labels.map(({ name, x, y, width }) => {
    let best = { cost: Infinity, direction: 0, box: buildLabelBox(x, y, width, 0) };
    DIRECTIONS.forEach((angle, direction) => {
      const box = buildLabelBox(x, y, width, angle);
      const isOutside = box.left < 2 || box.right > size.width - 2 || box.top < 2 || box.bottom > size.height - 2;
      const cost = direction * 0.1
        + (isOutside ? 50 : 0)
        + 40 * taken.filter((other) => box.left < other.right && box.right > other.left && box.top < other.bottom && box.bottom > other.top).length
        + 15 * points.filter((point) => point.x > box.left - 5 && point.x < box.right + 5 && point.y > box.top - 5 && point.y < box.bottom + 5).length
        + 4 * strokes.filter((stroke) => doesStrokeCross(stroke, box)).length
        - (lastDirections.get(name) === direction ? 3 : 0);
      if (cost < best.cost) best = { cost, direction, box };
    });
    taken.push(best.box);
    lastDirections.set(name, best.direction);
    return { name, left: best.box.left, middle: (best.box.top + best.box.bottom) / 2 };
  });
}

function buildLabelBox(x: number, y: number, width: number, angle: number): Box {
  const centerX = x + Math.cos(angle) * (DISTANCE + width / 2 - 3);
  const centerY = y + Math.sin(angle) * (DISTANCE + 1);
  return { left: centerX - width / 2, right: centerX + width / 2, top: centerY - LABEL_HEIGHT / 2, bottom: centerY + LABEL_HEIGHT / 2 };
}

function doesStrokeCross([x1, y1, x2, y2]: Stroke, { left, top, right, bottom }: Box): boolean {
  if (Math.max(x1, x2) < left || Math.min(x1, x2) > right || Math.max(y1, y2) < top || Math.min(y1, y2) > bottom) return false;
  // The stroke crosses when the corners are not all on one side of it.
  const sides = [[left, top], [right, top], [left, bottom], [right, bottom]].map(([x = 0, y = 0]) => (x2 - x1) * (y - y1) - (y2 - y1) * (x - x1));
  return Math.min(...sides) <= 0 && Math.max(...sides) >= 0;
}
