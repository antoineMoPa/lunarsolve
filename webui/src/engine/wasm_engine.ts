// The engine in the page: wasm in a Web Worker, so a long program does not freeze the page.
// A worker cannot be interrupted, so stopping a program ends the worker, and with it the variables.

import {
  createPlotSourceFrom, SessionEndedError,
  type CellResult, type Engine, type SymbolDoc, type EngineSession, type PlotSource, type SampleRequest,
} from "./engine_client.ts";
import type { WorkerReply, WorkerRequest } from "./worker_messages.ts";

const STOPPED_RESULT: CellResult = { outputs: [], error: { message: "stopped", undefinedName: null } };

type Pending = { resolve: (reply: WorkerReply) => void; reject: (error: Error) => void; isRun: boolean };

/** Distributes the request to the worker, and gives each answer to its asker. */
class WorkerSession implements EngineSession {
  readonly resetsOnStop = true;
  private lastRequestId = 0;
  private readonly pending = new Map<number, Pending>();
  private hasEnded = false;

  private constructor(private readonly worker: Worker) {
    worker.onmessage = (event: MessageEvent<WorkerReply>) => {
      const reply = event.data;
      if (typeof reply.id !== "number") return;
      const asker = this.pending.get(reply.id);
      this.pending.delete(reply.id);
      asker?.resolve(reply);
    };
    worker.onerror = () => this.endSession("the engine crashed");
  }

  /** Starts a worker and waits until the math library is loaded. */
  static startSession(engineFolder: URL): Promise<WorkerSession> {
    return new Promise((resolve, reject) => {
      const worker = new Worker(new URL("engine_worker.js", engineFolder), { type: "module" });
      worker.onmessage = (event: MessageEvent<WorkerReply>) => {
        const reply = event.data;
        if (reply.id === "ready") resolve(new WorkerSession(worker));
        else if (reply.id === "failed") reject(new Error(`cannot start the engine: ${(reply as { message: string }).message}`));
      };
      worker.onerror = () => {
        worker.terminate();
        reject(new Error("cannot start the engine"));
      };
    });
  }

  async runCell(source: string, waitsForEnd: boolean): Promise<CellResult | null> {
    const reply = await this.askWorker({ action: "run", source, waitsForEnd }, true);
    if (reply === null) return STOPPED_RESULT;
    const answer = JSON.parse((reply as { json: string }).json) as CellResult | { needsMoreLines: true };
    return "needsMoreLines" in answer ? null : answer;
  }

  async splitIntoCells(source: string): Promise<string[]> {
    const reply = await this.askWorker({ action: "split", source }, false);
    return (JSON.parse((reply as { json: string }).json) as { cells: string[] }).cells;
  }

  async listDocs(): Promise<SymbolDoc[]> {
    const reply = await this.askWorker({ action: "docs" }, false);
    return (JSON.parse((reply as { json: string }).json) as { docs: SymbolDoc[] }).docs;
  }

  async stopProgram(): Promise<void> {
    this.endSession("the program stopped, and its variables were reset");
  }

  async closeSession(): Promise<void> {
    this.endSession("this session has ended");
  }

  createPlotSource(plot: number): PlotSource {
    const sampleBytes = async (request: SampleRequest): Promise<ArrayBuffer> => {
      const reply = await this.askWorker({ action: "sample", ...request }, false);
      return (reply as { bytes: ArrayBuffer }).bytes;
    };
    return createPlotSourceFrom(sampleBytes, plot);
  }

  /** Resolves to null when a run ended because of a stop. */
  private askWorker(request: DistributiveOmit<WorkerRequest, "id">, isRun: boolean): Promise<WorkerReply | null> {
    if (this.hasEnded) return Promise.reject(new SessionEndedError("the program stopped, and its variables were reset"));
    const id = ++this.lastRequestId;
    return new Promise((resolve, reject) => {
      this.pending.set(id, {
        isRun,
        reject,
        resolve: (reply) => {
          if ("error" in reply) reject(new Error(reply.error));
          else resolve(reply);
        },
      });
      this.worker.postMessage({ id, ...request } as WorkerRequest);
    });
  }

  private endSession(reason: string): void {
    if (this.hasEnded) return;
    this.hasEnded = true;
    this.worker.terminate();
    for (const asker of this.pending.values()) {
      // The running cell is the one that stopped. The others lost their session.
      if (asker.isRun) asker.resolve({ id: 0, json: JSON.stringify(STOPPED_RESULT) });
      else asker.reject(new SessionEndedError(reason));
    }
    this.pending.clear();
  }
}

type DistributiveOmit<Type, Key extends PropertyKey> = Type extends unknown ? Omit<Type, Key> : never;

export class WasmEngine implements Engine {
  /** Loading the library takes a moment, so the next session is prepared before it is needed. */
  private spare: Promise<WorkerSession> | null = null;

  /** The folder of engine_worker.js and the wasm files: the page's own folder in the notebook. */
  constructor(private readonly engineFolder = new URL(".", document.baseURI), private readonly keepsSpare = true) {}

  async openSession(): Promise<EngineSession> {
    const session = await (this.spare ?? WorkerSession.startSession(this.engineFolder));
    if (!this.keepsSpare) return session;
    this.spare = WorkerSession.startSession(this.engineFolder);
    this.spare.catch(() => (this.spare = null));
    return session;
  }
}
