// The Samples pane: runnable examples in groups. A click adds the sample as a cell.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import { SAMPLES, type Sample } from "./sample_list.ts";

const PREVIEW_LINES = 3;

export function createSamplesPane(runSample: (source: string) => void): HTMLElement {
  const pane = createElement("div", { class: "samples-pane" });
  const groups = new Map<string, Sample[]>();
  for (const sample of SAMPLES) groups.set(sample.group, [...(groups.get(sample.group) ?? []), sample]);
  for (const [group, samples] of groups) {
    pane.append(createElement("details", { class: "sample-group", open: "" },
      createElement("summary", {}, group),
      ...samples.map((sample) => createSampleButton(sample, runSample))));
  }
  return pane;
}

function createSampleButton(sample: Sample, runSample: (source: string) => void): HTMLButtonElement {
  const lines = sample.source.split("\n");
  const preview = lines.slice(0, PREVIEW_LINES).join("\n") + (lines.length > PREVIEW_LINES ? "\n…" : "");
  const button = createButton("", "sample", () => runSample(sample.source), `Run: ${sample.title}`);
  button.append(
    createElement("span", { class: "sample-title" }, sample.title),
    createElement("code", { class: "sample-source" }, preview));
  return button;
}
