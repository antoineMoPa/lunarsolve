// The types of the engine API (vm/src/api.rs). HttpEngine and WasmEngine implement it.

export type Range = [start: number, end: number];
export type PlotShape = "curves" | "contours" | "heights" | "surfaces" | "complex" | "fractal";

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
  /** The GLSL functions of the complex plots. */
  shaderHelpers?: string;
}

/** Pixels are base64: rows of 1 (gray) or 3 (red, green, blue) bytes per pixel. */
export interface ImageDescription { kind: "image"; width: number; height: number; channels: 1 | 3; pixels: string }

/** `wav` is a base64 WAV file, mono, 16 bits. */
export interface SoundDescription { kind: "sound"; rate: number; count: number; wav: string }

export type Output =
  | { kind: "text"; text: string }
  | ({ kind: "formula" } & FormulaText)
  | PlotDescription
  | ImageDescription
  | SoundDescription;

export interface CellError { message: string; undefinedName: string | null }

export interface CellResult { outputs: Output[]; error: CellError | null }

export interface Mesh { positions: Float32Array; normals: Float32Array; triangles: Uint32Array }

/** The engine forgot the session, for example after a restart. */
export class SessionEndedError extends Error {}

/** Where a plot gets its points, for any visible ranges. */
export interface PlotSource {
  sampleLine(item: number, ranges: Range[]): Promise<Float64Array>;
  sampleMesh(item: number, ranges: Range[]): Promise<Mesh>;
}

/** What /api/sample takes, besides the session. A new field (like the time) goes here. */
export interface SampleRequest { plot: number; item: number; ranges: Range[] }

/** One program with its variables and plots. */
export interface EngineSession {
  /** Returns null when `waitsForEnd` is set and the source stops in the middle of a block. */
  runCell(source: string, waitsForEnd: boolean): Promise<CellResult | null>;
  splitIntoCells(source: string): Promise<string[]>;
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
    sampleLine: async (item, ranges) => new Float64Array(await sampleBytes({ plot, item, ranges })),
    sampleMesh: async (item, ranges) => readMesh(await sampleBytes({ plot, item, ranges })),
  };
}

function readMesh(bytes: ArrayBuffer): Mesh {
  const [vertexCount = 0, triangleCount = 0] = new Uint32Array(bytes, 0, 2);
  const vectorBytes = vertexCount * 12;
  return {
    positions: new Float32Array(bytes, 8, vertexCount * 3),
    normals: new Float32Array(bytes, 8 + vectorBytes, vertexCount * 3),
    triangles: new Uint32Array(bytes, 8 + 2 * vectorBytes, triangleCount * 3),
  };
}
