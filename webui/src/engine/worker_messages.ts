// What the page and its engine worker say to each other.

import type { SampleRequest } from "./engine_client.ts";

export type WorkerRequest =
  | { id: number; action: "run"; source: string; waitsForEnd: boolean }
  | { id: number; action: "split"; source: string }
  | { id: number; action: "docs" }
  | ({ id: number; action: "sample" } & SampleRequest);

export type WorkerReply =
  | { id: "ready" }
  | { id: "failed"; message: string }
  | { id: number; json: string }
  | { id: number; bytes: ArrayBuffer }
  | { id: number; error: string };
