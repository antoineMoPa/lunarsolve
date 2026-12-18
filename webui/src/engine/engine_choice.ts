// The page talks to the engine of the build: `lunarsolve --web` (HTTP) or wasm (static page).

import type { Engine } from "./engine_client.ts";
import { HttpEngine } from "./http_engine.ts";
import { WasmEngine } from "./wasm_engine.ts";

declare const ENGINE_KIND: "http" | "wasm";

export function createEngine(): Engine {
  return ENGINE_KIND === "wasm" ? new WasmEngine() : new HttpEngine();
}
