// Reads a sampled curve, as the engine sends it: x and y of every point in turn.

/** The height of the curve between its two nearest points, or NaN in a gap. */
export function readCurveValue(line: Float64Array, x: number): number {
  let low = 0;
  let high = line.length / 2 - 1;
  if (high < 1 || x < (line[0] ?? 0) || x > (line[2 * high] ?? 0)) return NaN;
  while (high - low > 1) {
    const middle = (low + high) >> 1;
    if ((line[2 * middle] ?? 0) <= x) low = middle;
    else high = middle;
  }
  const [startX = 0, startY = 0, endX = 0, endY = 0] = line.subarray(2 * low, 2 * low + 4);
  if (x === startX) return startY;
  if (x === endX) return endY;
  return endX === startX ? startY : startY + ((endY - startY) * (x - startX)) / (endX - startX);
}
