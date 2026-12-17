// The API of vm/src/web.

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

export class EngineSession {
  private constructor(private readonly id: number) {}

  static async openSession(): Promise<EngineSession> {
    const response = await postRequest("open", {});
    return new EngineSession(((await response.json()) as { session: number }).session);
  }

  /** Returns null when `waitsForEnd` is set and the source stops in the middle of a block. */
  async runCell(source: string, waitsForEnd: boolean): Promise<CellResult | null> {
    const response = await postRequest("run", { session: this.id, source, waitsForEnd });
    const answer = (await response.json()) as CellResult | { needsMoreLines: true };
    return "needsMoreLines" in answer ? null : answer;
  }

  async splitIntoCells(source: string): Promise<string[]> {
    const response = await postRequest("split", { session: this.id, source });
    return ((await response.json()) as { cells: string[] }).cells;
  }

  async stopProgram(): Promise<void> {
    await postRequest("stop", { session: this.id });
  }

  async closeSession(): Promise<void> {
    await postRequest("close", { session: this.id });
  }

  createPlotSource(plot: number): PlotSource {
    const sampleBytes = async (item: number, ranges: Range[]): Promise<ArrayBuffer> => {
      const response = await postRequest("sample", { session: this.id, plot, item, ranges });
      return response.arrayBuffer();
    };
    return {
      sampleLine: async (item, ranges) => new Float64Array(await sampleBytes(item, ranges)),
      sampleMesh: async (item, ranges) => readMesh(await sampleBytes(item, ranges)),
    };
  }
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

async function postRequest(action: string, body: object): Promise<Response> {
  let response: Response;
  try {
    response = await fetch(`/api/${action}`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body),
    });
  } catch {
    throw new Error("lunarsolve stopped. Start it again with: lunarsolve --web");
  }
  if (response.ok) return response;
  const { message } = (await response.json()) as { message: string };
  throw response.status === 410 ? new SessionEndedError(message) : new Error(message);
}
