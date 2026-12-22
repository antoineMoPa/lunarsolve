// npm run docs:results: runs every example of the docs once with the wasm engine of dist-static/, and saves the
// results in example_results.json. The build reads that file, so it never runs the examples itself: run this again
// after changing samples, function examples, or what the engine gives for them.
//   node scripts/docs_site/save_example_results.ts [engine folder]

import { availableParallelism } from "node:os";
import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { isMainThread, parentPort, Worker, workerData } from "node:worker_threads";

import { listExampleSources, runExample, startNodeEngine, type ExampleRun, type ExampleSource } from "./site_sources.ts";
import { SAVED_RUNS_FILE } from "./write_docs_site.ts";

interface Job { engineFolder: string; examples: ExampleSource[] }

if (isMainThread) {
  const engineFolder = process.argv[2] ?? fileURLToPath(new URL("../../dist-static", import.meta.url));
  const started = Date.now();
  const { examples } = await listExampleSources(engineFolder);
  const threadCount = Math.max(1, Math.min(availableParallelism(), 12));
  // Every worker takes every n-th source, so the slow circuit examples spread out.
  const slices = Array.from({ length: threadCount }, (_, thread) => examples.filter((_, index) => index % threadCount === thread));
  const answers = await Promise.all(slices.map((slice) => runInWorker({ engineFolder, examples: slice })));
  const runs = Object.fromEntries(answers.flat().sort(([a], [b]) => a.localeCompare(b)));
  writeFileSync(SAVED_RUNS_FILE, `${JSON.stringify(runs, null, 1)}\n`);
  const failed = Object.entries(runs).filter(([, run]) => run.error);
  console.log(`saved the results of ${examples.length} examples in ${((Date.now() - started) / 1000).toFixed(1)} s, with ${threadCount} threads`);
  for (const [source, run] of failed) console.warn(`stops with an error: ${run.error}\n  ${source.split("\n").join("\n  ")}`);
} else {
  const { engineFolder, examples } = workerData as Job;
  const startEngine = await startNodeEngine(engineFolder);
  // One engine for each example: an example must not see the variables of another one.
  parentPort!.postMessage(examples.map(({ source, cells }) => [source, runExample(startEngine(), cells)]));
}

function runInWorker(job: Job): Promise<[string, ExampleRun][]> {
  return new Promise((resolve, reject) => {
    const worker = new Worker(new URL(import.meta.url), { workerData: job });
    worker.once("message", resolve);
    worker.once("error", reject);
  });
}
