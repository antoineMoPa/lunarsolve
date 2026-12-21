// The types of the engine API (app/src/api.rs). HttpEngine and WasmEngine implement it.

export type Range = [start: number, end: number];
export type PlotShape = "curves" | "contours" | "heights" | "surfaces" | "heatmap" | "volume" | "spherical" | "complex" | "fractal";

export interface FormulaText { text: string; latex: string }

/** A complex formula that the graphics card draws: a GLSL vec2 expression of v0 (z) and v1 (c). */
export interface ShaderFormula extends FormulaText { glsl?: string; iterations?: number; isJulia?: boolean }

export interface PlotDescription {
  kind: "plot";
  id: number;
  shape: PlotShape;
  axes: string[];
  ranges: Range[];
  items: ShaderFormula[];
  /** The values that get the two end colors, for plots that show values as colors. */
  colorRange?: Range;
  /** The values of `t` of an animated plot. */
  time?: Range;
  /** The GLSL functions of the complex plots. */
  shaderHelpers?: string;
}

/** Pixels are base64: rows of 1 (gray) or 3 (red, green, blue) bytes per pixel. */
export interface ImageDescription { kind: "image"; width: number; height: number; channels: 1 | 3; pixels: string }

/** `wav` is a base64 WAV file, mono, 16 bits. */
export interface SoundDescription { kind: "sound"; rate: number; count: number; wav: string }

/** The Game of Life, run by the graphics card. `cells` is base64, one byte (0 or 1) per cell, row by row; null starts at random. */
export interface LifeDescription {
  kind: "life"; width: number; height: number; rule: string;
  /** How many live neighbours give birth to a cell, or keep it alive. */
  birth: number[]; survive: number[];
  /** One 0 or 1 per cell, row by row, or null for a random start. */
  cells: number[] | null;
}

/** A condition on the integers i, j and t, as a GLSL bool expression, with the GLSL functions that it calls. */
export interface BitplotDescription {
  kind: "bitplot"; formula: string; glsl: string; shaderHelpers: string;
  /** The cell in the bottom left corner (i, j), and how many cells high the picture is. */
  view: [i: number, j: number, size: number];
}

/** One state of a quantum picture: amplitudes as [real, imaginary], and each qubit's Bloch vector [x, y, z]. */
export interface QuantumState { amplitudes: [number, number][]; bloch: [number, number, number][] }

/** A gate of a circuit, on qubits from 1. Its first `controls` qubits are controls. */
export interface CircuitStep { label: string; qubits: number[]; controls: number }

/** bloch(state), show_state(state) or circuit(...). A circuit has one state per step, the start first; an animated state one per frame of `time`. */
export interface QuantumDescription {
  kind: "quantum"; view: "bloch" | "bars" | "circuit"; qubits: number;
  steps: CircuitStep[]; states: QuantumState[]; time?: Range;
}

/** A part of a circuit, between two nodes ("gnd" is the ground). Diodes go from anode to cathode, transistors from collector or drain to emitter or source, with the base or gate as `control`. `value` is for people: "1 kΩ", "sine 5 V 50 Hz". */
export interface CircuitPart {
  kind: "resistor" | "capacitor" | "inductor" | "voltage_source" | "current_source"
    | "diode" | "led" | "zener" | "npn" | "pnp" | "nmos" | "pmos"
    | "opamp" | "switch" | "current_probe" | "transformer";
  label: string; value: string; nodes: [plus: string, minus: string, ...control: string[]];
}

/**
 * A scope probe: the voltage of `plus` minus `minus`, or with `unit` "A" the current of the current
 * probe named `part`, from `plus` to `minus`. `channel` counts from 0 and picks the color.
 */
export interface CircuitProbe { channel: number; label: string; plus: string; minus: string; unit?: string; part?: string | null }

/** schematic(...): the drawing of a circuit, with its probes as colored flags. */
export interface SchematicDescription { kind: "schematic"; parts: CircuitPart[]; probes: CircuitProbe[] }

/** One trace of a scope. `values[k]` is at the time `start + k*step` of its run (or the k-th point of an xy picture). */
export interface ScopeChannel { label: string; unit: string }

/** Samples of every channel at the same times: `values[channel][k]` at `start + k*step` seconds. */
export interface ScopeRun { start: number; step: number; values: number[][] }

/**
 * scope(circuit, duration), scope(signals..., rate), constellation(symbols...).
 * - `transient`: from the moment the circuit is switched on (everything at 0), or the samples of a signal.
 * - `steady`: the same times once the start has died away; null when the sources repeat with no period, with `steadyNote` saying why.
 * - `display`: "yt" draws value against time; "xy" draws channel 1 against channel 2 (and 3 against 4); "dots" is xy without lines (constellations).
 * - `period`: the period of the sources in seconds, when they have one, for a trigger.
 * - `symbolStep`: for eye diagrams of modulated signals, the length of a symbol in seconds.
 */
export interface ScopeDescription {
  kind: "scope";
  schematic: SchematicDescription | null;
  channels: ScopeChannel[];
  transient: ScopeRun;
  steady: ScopeRun | null;
  steadyNote: string | null;
  display: "yt" | "xy" | "dots";
  period: number | null;
  symbolStep: number | null;
}

/** One system of a Bode plot: values at each frequency in Hz. Gains are in dB (null where infinite), phases in degrees. */
export interface BodeSystem {
  label: string; frequencies: number[]; magnitude: (number | null)[]; phase: (number | null)[];
  /** The frequencies of its poles and zeros, in Hz. */
  corners: number[];
  /** "s" for H(s) and circuits, "z" for digital filters: where its poles and zeros lie, as [real, imaginary]. */
  plane: "s" | "z"; zeros: [number, number][]; poles: [number, number][];
}

/** bode(...): circuits and digital filters on one log frequency axis, with the schematic of the first circuit. */
export interface BodeDescription { kind: "bode"; view: "bode" | "pz"; schematic: SchematicDescription | null; systems: BodeSystem[] }

export type PlanePoint = [x: number, y: number];

/** A number, "x", "y", "π", or a lisp prefix form like ["+", ["^", "x", 2], -1]. */
export type CurveFormula = number | string | CurveFormula[];

export type GeometryShape =
  | { shape: "point"; at: PlanePoint }
  | { shape: "segment"; from: PlanePoint; to: PlanePoint }
  | { shape: "ray"; from: PlanePoint; through: PlanePoint }
  /** a*x + b*y + c = 0 */
  | { shape: "line"; a: number; b: number; c: number }
  | { shape: "circle"; center: PlanePoint; radius: number }
  | { shape: "polygon"; points: PlanePoint[] }
  /** Where the formula is 0. */
  | { shape: "curve"; formula: CurveFormula };

/** `group` is the argument of draw that the item comes from, `label` the variable written there. Points have an empty legend text. */
export type GeometryItem = GeometryShape & FormulaText & { group: number; label: string | null };

/** A point of space: draw shows points and segments with 3 coordinates in 3D. */
export type SpacePoint = [x: number, y: number, z: number];

export type SpaceItem = ({ shape: "point"; at: SpacePoint } | { shape: "segment"; from: SpacePoint; to: SpacePoint })
  & FormulaText & { group: number; label: string | null };

/** draw(...). With `space`, every item is a SpaceItem. */
export interface GeometryDescription { kind: "geometry"; text: string; items: GeometryItem[]; space?: boolean }

/** bar_plot(rows), histogram(data): one bar per label. */
export interface BarsDescription { kind: "bars"; text: string; labels: string[]; values: number[] }

/** One method: the cells it explored in order, how far each one is, and the way it found (empty when there is none). Cells count row by row. */
export interface SearchRun { name: string; order: number[]; distances: number[]; path: number[]; cost: number | null }

/** An obstacle of grid_map. Its points are in map coordinates: [1, 1] is the middle of the cell at the bottom left. A circle has its center. */
export interface MapOutline { kind: "point" | "segment" | "polygon" | "circle"; points: PlanePoint[]; radius: number; cost: number }

/** explore(map, methods...). A map of texts has no outlines. */
export interface SearchDescription { kind: "search"; text: string; width: number; height: number; rows: string[]; outlines: MapOutline[]; runs: SearchRun[] }

export type Output =
  | { kind: "text"; text: string }
  | ({ kind: "formula" } & FormulaText)
  | PlotDescription
  | ImageDescription
  | SoundDescription
  | LifeDescription
  | BitplotDescription
  | QuantumDescription
  | SchematicDescription
  | ScopeDescription
  | BodeDescription
  | GeometryDescription
  | SearchDescription
  | BarsDescription;

export interface CellError { message: string; undefinedName: string | null }

export interface CellResult { outputs: Output[]; error: CellError | null }

/** A function or symbol of lib/docs.lisp, for the Docs pane and `help name`. */
export interface SymbolDoc {
  name: string;
  group: string;
  signature: string;
  summary: string;
  parameters: { name: string; text: string }[];
  /** Runs on its own. Empty when there is none. */
  example: string;
}

/** `values` has one number per vertex, for its color. It is empty for a surface of one color. */
export interface Mesh { positions: Float32Array; normals: Float32Array; values: Float32Array; triangles: Uint32Array }

/** The values at every point of a regular grid, the first axis fastest. NaN where there is none. */
export interface Grid { sides: number[]; values: Float32Array }

/** The engine forgot the session, for example after a restart. */
export class SessionEndedError extends Error {}

/** Where a plot gets its points, for any visible ranges, and the time `t` of animated plots. */
export interface PlotSource {
  sampleLine(item: number, ranges: Range[], time?: number): Promise<Float64Array>;
  sampleMesh(item: number, ranges: Range[], time?: number): Promise<Mesh>;
  /** For heatmap (2 ranges) and volume (3 ranges). */
  sampleGrid(item: number, ranges: Range[], time?: number): Promise<Grid>;
}

/** What /api/sample takes, besides the session. A new field (like the time) goes here. */
export interface SampleRequest { plot: number; item: number; ranges: Range[]; time?: number }

/** One program with its variables and plots. */
export interface EngineSession {
  /** Returns null when `waitsForEnd` is set and the source stops in the middle of a block. */
  runCell(source: string, waitsForEnd: boolean): Promise<CellResult | null>;
  splitIntoCells(source: string): Promise<string[]>;
  listDocs(): Promise<SymbolDoc[]>;
  /** Ends the running program. A session that cannot do it without losing its variables says so in `resetsOnStop`. */
  stopProgram(): Promise<void>;
  readonly resetsOnStop: boolean;
  closeSession(): Promise<void>;
  createPlotSource(plot: number): PlotSource;
}

/** Where programs run: in `lunarsolve --web` (HTTP) or in the page (WebAssembly). */
export interface Engine {
  openSession(): Promise<EngineSession>;
}

/** Builds a plot source from one function that returns the bytes of a sample. */
export function createPlotSourceFrom(sampleBytes: (request: SampleRequest) => Promise<ArrayBuffer>, plot: number): PlotSource {
  return {
    sampleLine: async (item, ranges, time) => new Float64Array(await sampleBytes({ plot, item, ranges, time })),
    sampleMesh: async (item, ranges, time) => readMesh(await sampleBytes({ plot, item, ranges, time })),
    sampleGrid: async (item, ranges, time) => readGrid(await sampleBytes({ plot, item, ranges, time }), ranges.length),
  };
}

function readMesh(bytes: ArrayBuffer): Mesh {
  const [vertexCount = 0, triangleCount = 0, valueCount = 0] = new Uint32Array(bytes, 0, 3);
  const vectorBytes = vertexCount * 12;
  return {
    positions: new Float32Array(bytes, 12, vertexCount * 3),
    normals: new Float32Array(bytes, 12 + vectorBytes, vertexCount * 3),
    values: new Float32Array(bytes, 12 + 2 * vectorBytes, valueCount),
    triangles: new Uint32Array(bytes, 12 + 2 * vectorBytes + 4 * valueCount, triangleCount * 3),
  };
}

function readGrid(bytes: ArrayBuffer, axisCount: number): Grid {
  return { sides: [...new Uint32Array(bytes, 0, axisCount)], values: new Float32Array(bytes, 4 * axisCount) };
}
