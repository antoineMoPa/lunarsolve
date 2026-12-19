// The engine of `lunarsolve --web`: a server on this computer, spoken to with JSON.

import { trackDrawingWork } from "../assistant/drawing_frames.ts";
import {
  createPlotSourceFrom, SessionEndedError,
  type CellResult, type Engine, type SymbolDoc, type EngineSession, type PlotSource, type SampleRequest,
} from "./engine_client.ts";

export class HttpEngine implements Engine {
  async openSession(): Promise<EngineSession> {
    const response = await postRequest("open", {});
    return new HttpSession(((await response.json()) as { session: number }).session);
  }
}

class HttpSession implements EngineSession {
  readonly resetsOnStop = false;

  constructor(private readonly id: number) {}

  async runCell(source: string, waitsForEnd: boolean): Promise<CellResult | null> {
    const response = await postRequest("run", { session: this.id, source, waitsForEnd });
    const answer = (await response.json()) as CellResult | { needsMoreLines: true };
    return "needsMoreLines" in answer ? null : answer;
  }

  async splitIntoCells(source: string): Promise<string[]> {
    const response = await postRequest("split", { session: this.id, source });
    return ((await response.json()) as { cells: string[] }).cells;
  }

  async listDocs(): Promise<SymbolDoc[]> {
    const response = await postRequest("docs", { session: this.id });
    return ((await response.json()) as { docs: SymbolDoc[] }).docs;
  }

  async stopProgram(): Promise<void> {
    await postRequest("stop", { session: this.id });
  }

  async closeSession(): Promise<void> {
    await postRequest("close", { session: this.id });
  }

  createPlotSource(plot: number): PlotSource {
    const sampleBytes = async (request: SampleRequest): Promise<ArrayBuffer> => {
      const response = await postRequest("sample", { session: this.id, ...request });
      return response.arrayBuffer();
    };
    return createPlotSourceFrom((request) => trackDrawingWork(sampleBytes(request)), plot);
  }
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
