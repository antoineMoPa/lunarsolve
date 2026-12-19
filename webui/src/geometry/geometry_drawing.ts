// Draws the items of a picture on a canvas: fills first, then strokes, points and names.

import type { GeometryItem, PlanePoint } from "../engine/engine_client.ts";
import type { PlaneView } from "../plots/plane_view.ts";
import { ITEM_COLORS, PANEL_COLOR, TEXT_COLOR } from "../plots/plot_colors.ts";
import { compileCurveFormula, sampleCurve, type PlaneFunction } from "./curve_sampling.ts";
import { placeLabels, type Stroke } from "./label_placement.ts";
import { clipStraightItem } from "./view_fitting.ts";

/** Points that a formula gives. Points with a literal are white, because they can move. */
const POINT_COLOR = "#d28e05";
const SHAPE_COLORS = ITEM_COLORS.filter((color) => color !== POINT_COLOR);
const CURVE_SQUARE_PX = 4;
const LABEL_FONT = "italic 14px -apple-system, system-ui, sans-serif";

/** One entry per group that has text, in the order of draw. */
export interface LegendEntry { group: number; color: string; text: string; latex: string }

export function listLegendEntries(items: GeometryItem[]): LegendEntry[] {
  const entries = new Map<number, LegendEntry>();
  for (const { group, text, latex } of items) {
    if (entries.has(group) || (text === "" && latex === "")) continue;
    entries.set(group, { group, text, latex, color: SHAPE_COLORS[entries.size % SHAPE_COLORS.length]! });
  }
  return [...entries.values()];
}

export class GeometryDrawing {
  private readonly colors: Map<number, string>;
  private readonly curves = new Map<GeometryItem, PlaneFunction>();

  constructor(private readonly items: GeometryItem[], private readonly lastDirections: Map<string, number>) {
    this.colors = new Map(listLegendEntries(items).map(({ group, color }) => [group, color]));
    for (const item of items) if (item.shape === "curve") this.curves.set(item, compileCurveFormula(item.formula));
  }

  /** `held` is where the pointer holds a point, ahead of the engine. */
  drawItems(context: CanvasRenderingContext2D, view: PlaneView, size: { width: number; height: number }, movableNames: ReadonlySet<string>, held: { name: string; at: PlanePoint } | null): void {
    context.lineWidth = 2;
    context.lineJoin = "round";
    context.lineCap = "round";
    for (const item of this.items) if (item.shape === "polygon") this.fillPolygon(context, view, item);
    const strokes: Stroke[] = [];
    for (const item of this.items) {
      const itemStrokes = this.listStrokes(item, view, size);
      if (itemStrokes.length === 0) continue;
      context.strokeStyle = this.getColor(item);
      context.beginPath();
      if (item.shape === "circle") {
        context.arc(view.locateX(item.center[0]), view.locateY(item.center[1]), measureRadius(item.radius, view), 0, 2 * Math.PI);
      } else {
        traceStrokes(context, itemStrokes);
      }
      context.stroke();
      strokes.push(...itemStrokes);
    }
    this.drawPoints(context, view, size, strokes, movableNames, held);
  }

  private getColor(item: GeometryItem): string {
    return this.colors.get(item.group) ?? POINT_COLOR;
  }

  private fillPolygon(context: CanvasRenderingContext2D, view: PlaneView, item: GeometryItem & { shape: "polygon" }): void {
    context.beginPath();
    for (const [x, y] of item.points) context.lineTo(view.locateX(x), view.locateY(y));
    context.globalAlpha = 0.13;
    context.fillStyle = this.getColor(item);
    context.fill();
    context.globalAlpha = 1;
  }

  /** Short straight strokes, in pixels. Labels avoid them too. */
  private listStrokes(item: GeometryItem, view: PlaneView, { width, height }: { width: number; height: number }): Stroke[] {
    const buildStroke = ([x1, y1]: PlanePoint, [x2, y2]: PlanePoint): Stroke => [view.locateX(x1), view.locateY(y1), view.locateX(x2), view.locateY(y2)];
    if (item.shape === "polygon") return item.points.map((point, index) => buildStroke(point, item.points[(index + 1) % item.points.length]!));
    if (item.shape === "circle") {
      const locate = (index: number): PlanePoint => {
        const angle = (index / 48) * 2 * Math.PI;
        return [item.center[0] + item.radius * Math.cos(angle), item.center[1] + item.radius * Math.sin(angle)];
      };
      return Array.from({ length: 48 }, (_, index) => buildStroke(locate(index), locate(index + 1)));
    }
    const evaluate = this.curves.get(item);
    if (evaluate) {
      const ends = sampleCurve(evaluate, view.x, view.y, Math.ceil(width / CURVE_SQUARE_PX), Math.ceil(height / CURVE_SQUARE_PX));
      const strokes: Stroke[] = [];
      for (let index = 0; index < ends.length; index += 4) strokes.push(buildStroke([ends[index]!, ends[index + 1]!], [ends[index + 2]!, ends[index + 3]!]));
      return strokes;
    }
    const visible = clipStraightItem(item, view);
    return visible ? [buildStroke(...visible)] : [];
  }

  private drawPoints(context: CanvasRenderingContext2D, view: PlaneView, size: { width: number; height: number }, strokes: Stroke[], movableNames: ReadonlySet<string>, held: { name: string; at: PlanePoint } | null): void {
    const points = this.items.filter((item) => item.shape === "point").map((item) => {
      const [x, y] = held && item.label === held.name ? held.at : item.at;
      return { item, x: view.locateX(x), y: view.locateY(y) };
    });
    context.strokeStyle = PANEL_COLOR;
    for (const { item, x, y } of points) {
      context.fillStyle = item.label !== null && movableNames.has(item.label) ? TEXT_COLOR : this.getColor(item);
      context.beginPath();
      context.arc(x, y, item.label === null ? 4 : 5, 0, 2 * Math.PI);
      context.fill();
      context.stroke();
    }

    context.font = LABEL_FONT;
    context.fillStyle = TEXT_COLOR;
    context.textAlign = "left";
    context.textBaseline = "middle";
    const labels = points.flatMap(({ item: { label }, x, y }) => {
      const isVisible = x > -5 && y > -5 && x < size.width + 5 && y < size.height + 5;
      return label !== null && isVisible ? [{ name: label, x, y, width: context.measureText(label).width }] : [];
    });
    // The outline keeps names readable where a line has to cross them.
    context.lineWidth = 4;
    for (const { name, left, middle } of placeLabels(labels, points, strokes, size, this.lastDirections)) {
      context.strokeText(name, left, middle);
      context.fillText(name, left, middle);
    }
  }
}

function measureRadius(radius: number, view: PlaneView): number {
  return Math.abs(view.locateX(radius) - view.locateX(0));
}

function traceStrokes(context: CanvasRenderingContext2D, strokes: Stroke[]): void {
  let endX = NaN, endY = NaN;
  for (const [x1, y1, x2, y2] of strokes) {
    // One path for connected strokes, so that their corners are round.
    if (x1 !== endX || y1 !== endY) context.moveTo(x1, y1);
    context.lineTo(x2, y2);
    [endX, endY] = [x2, y2];
  }
}
