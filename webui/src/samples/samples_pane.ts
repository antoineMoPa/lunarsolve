// The Samples pane: runnable examples in groups. A click adds the sample as a cell.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import { SAMPLES, type Sample } from "./sample_list.ts";

const PREVIEW_LINES = 3;

/** runSample calls whenDone once the sample's cell has run. */
export type SampleRunner = (source: string, whenDone: () => void) => void;

export function createSamplesPane(runSample: SampleRunner): HTMLElement {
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

function createSampleButton(sample: Sample, runSample: SampleRunner): HTMLButtonElement {
  const lines = sample.source.split("\n");
  const preview = lines.slice(0, PREVIEW_LINES).join("\n") + (lines.length > PREVIEW_LINES ? "\n…" : "");
  // A second click while the sample runs would add it twice.
  const button = createButton("", "sample", () => {
    if (button.classList.contains("running")) return;
    button.classList.add("running");
    button.setAttribute("aria-busy", "true");
    runSample(sample.source, () => {
      button.classList.remove("running");
      button.removeAttribute("aria-busy");
    });
  }, `Run: ${sample.title}`);
  button.append(
    createElement("span", { class: "sample-title" }, sample.title),
    createElement("code", { class: "sample-source" }, preview));
  return button;
}
