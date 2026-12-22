// Checked for contrast and color blindness on the panel color, in this order. The library
// refuses more formulas than colors.

export const ITEM_COLORS = ["#338ced", "#e76624", "#00a888", "#d28e05", "#e24d8b", "#0aac23", "#9887ef", "#eb6263"] as const;

/** The colors around the formulas: the panel, its grid and its labels. The notebook is dark, the docs pages light. */
export interface PlotTheme {
  panel: string;
  grid: string;
  axis: string;
  label: string;
  text: string;
  /** The Bloch sphere: its circles in front, and behind. */
  sphereLine: string;
  sphereBackLine: string;
  /** Path search maps: a free cell, a wall, and the line under a path. */
  mapFree: string;
  mapWall: string;
  mapLine: string;
  mapText: string;
  /** The path that the search found, over its line. */
  mapPath: string;
}

const DARK_THEME: PlotTheme = {
  panel: "#171a21", grid: "#232833", axis: "#4a5263", label: "#8b93a5", text: "#e6e8ee",
  sphereLine: "#3a4152", sphereBackLine: "#262b36",
  mapFree: "#1f2430", mapWall: "#59637a", mapLine: "#171a21", mapText: "#c9cfdb", mapPath: "#ffffff",
};

const LIGHT_THEME: PlotTheme = {
  panel: "#ffffff", grid: "#eceef2", axis: "#b4bac6", label: "#6b7280", text: "#1b1e24",
  sphereLine: "#b4bac6", sphereBackLine: "#e3e6ec",
  mapFree: "#f1f2f5", mapWall: "#9aa2b5", mapLine: "#ffffff", mapText: "#4a5060", mapPath: "#1b1e24",
};

// Live bindings: a view reads them when it draws, so usePlotTheme changes every picture drawn after it.
export let PANEL_COLOR = DARK_THEME.panel;
export let GRID_COLOR = DARK_THEME.grid;
export let AXIS_COLOR = DARK_THEME.axis;
export let LABEL_COLOR = DARK_THEME.label;
export let TEXT_COLOR = DARK_THEME.text;
export let plotTheme: PlotTheme = DARK_THEME;
export const LABEL_FONT = "11px -apple-system, system-ui, sans-serif";

/** The notebook is dark. The docs pages are light. */
export enum PlotThemeName {
  Dark = "dark",
  Light = "light",
}

const THEMES: Record<PlotThemeName, PlotTheme> = { [PlotThemeName.Dark]: DARK_THEME, [PlotThemeName.Light]: LIGHT_THEME };

/** Call it before the first plot: the lines of a 3D plot keep the colors they started with. */
export function usePlotTheme(name: PlotThemeName): void {
  plotTheme = THEMES[name];
  ({ panel: PANEL_COLOR, grid: GRID_COLOR, axis: AXIS_COLOR, label: LABEL_COLOR, text: TEXT_COLOR } = plotTheme);
}

export function getItemColor(index: number): string {
  return ITEM_COLORS[index % ITEM_COLORS.length] ?? ITEM_COLORS[0];
}
