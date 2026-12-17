// Checked for contrast and color blindness on the panel color, in this order. The library
// refuses more formulas than colors.

export const ITEM_COLORS = ["#338ced", "#e76624", "#00a888", "#d28e05", "#e24d8b", "#0aac23", "#9887ef", "#eb6263"] as const;

export const PANEL_COLOR = "#171a21";
export const GRID_COLOR = "#232833";
export const AXIS_COLOR = "#4a5263";
export const LABEL_COLOR = "#8b93a5";
export const TEXT_COLOR = "#e6e8ee";
export const LABEL_FONT = "11px -apple-system, system-ui, sans-serif";

export function getItemColor(index: number): string {
  return ITEM_COLORS[index % ITEM_COLORS.length] ?? ITEM_COLORS[0];
}
