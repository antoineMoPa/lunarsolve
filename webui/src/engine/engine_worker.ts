// Runs in a Web Worker: one wasm engine, one session. Stopping a program ends the worker.

import type { WorkerReply, WorkerRequest } from "./worker_messages.ts";

/** What wasm-bindgen generates for /wasm. */
interface WasmEngine {
  run_cell(source: string, waitsForEnd: boolean): string;
  split_into_cells(source: string): string;
  list_docs(): string;
  sample_plot(plot: number, item: number, rangesJson: string, time: number): Uint8Array;
}
interface WasmModule {
  default(options: { module_or_path: URL }): Promise<unknown>;
  Engine: new () => WasmEngine;
}

const scope = self as unknown as {
  location: Location;
  postMessage(reply: WorkerReply, transfer?: Transferable[]): void;
  onmessage: ((event: MessageEvent<WorkerRequest>) => void) | null;
};

function sendReply(reply: WorkerReply, transfer: Transferable[] = []): void {
  scope.postMessage(reply, transfer);
}

async function startEngine(): Promise<WasmEngine> {
  // The files sit next to this one. The URL is built at run time, so the bundler leaves it.
  const glueUrl = new URL("lunarsolve_wasm.js", scope.location.href);
  const glue = (await import(glueUrl.href)) as WasmModule;
  await glue.default({ module_or_path: new URL("lunarsolve_wasm_bg.wasm", scope.location.href) });
  return new glue.Engine();
}

function answerRequest(engine: WasmEngine, request: WorkerRequest): void {
  try {
    if (request.action === "run") {
      sendReply({ id: request.id, json: engine.run_cell(request.source, request.waitsForEnd) });
    } else if (request.action === "split") {
      sendReply({ id: request.id, json: engine.split_into_cells(request.source) });
    } else if (request.action === "docs") {
      sendReply({ id: request.id, json: engine.list_docs() });
    } else {
      const bytes = engine.sample_plot(request.plot, request.item, JSON.stringify(request.ranges), request.time ?? 0);
      const copy = bytes.slice().buffer;
      sendReply({ id: request.id, bytes: copy }, [copy]);
    }
  } catch (error) {
    sendReply({ id: request.id, error: error instanceof Error ? error.message : String(error) });
  }
}

try {
  const engine = await startEngine();
  scope.onmessage = (event) => answerRequest(engine, event.data);
  sendReply({ id: "ready" });
} catch (error) {
  sendReply({ id: "failed", message: error instanceof Error ? error.message : String(error) });
}
