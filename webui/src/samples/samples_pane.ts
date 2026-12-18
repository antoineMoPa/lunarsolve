// The Samples pane: a filter, then runnable examples in groups. A click adds the sample as a cell.

import { createButton, createElement } from "../shared/dom_helpers.ts";
import { SAMPLES, type Sample } from "./sample_list.ts";

const PREVIEW_LINES = 3;

/** runSample calls whenDone once the sample's cell has run. */
export type SampleRunner = (source: string, whenDone: () => void) => void;

export function createSamplesPane(runSample: SampleRunner): HTMLElement {
  const pane = createElement("div", { class: "samples-pane" });
  const filter = createElement("input", {
    class: "samples-filter", type: "search", placeholder: "Filter samples…", "aria-label": "Filter samples",
  });
  const emptyNote = createElement("p", { class: "samples-empty", hidden: "" }, "No sample matches.");
  const groups = new Map<string, Sample[]>();
  for (const sample of SAMPLES) groups.set(sample.group, [...(groups.get(sample.group) ?? []), sample]);
  pane.append(createElement("div", { class: "samples-filter-bar" }, filter), emptyNote);
  for (const [group, samples] of groups) {
    pane.append(createElement("details", { class: "sample-group", open: "" },
      createElement("summary", {}, group),
      ...samples.map((sample) => createSampleButton(sample, runSample))));
  }
  filter.addEventListener("input", () => filterSampleButtons(pane, filter.value));
  filter.addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || filter.value === "") return;
    filter.value = "";
    filterSampleButtons(pane, "");
  });
  return pane;
}

/** Shows the samples whose group, title or source holds every word of the query, and hides empty groups. */
function filterSampleButtons(pane: HTMLElement, query: string): void {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  let shownCount = 0;
  for (const group of pane.querySelectorAll<HTMLDetailsElement>(".sample-group")) {
    const groupName = group.querySelector("summary")?.textContent ?? "";
    let shownInGroup = 0;
    for (const button of group.querySelectorAll<HTMLButtonElement>("button.sample")) {
      const haystack = `${groupName} ${button.dataset.search ?? ""}`.toLowerCase();
      const matches = words.every((word) => haystack.includes(word));
      button.hidden = !matches;
      if (matches) shownInGroup += 1;
    }
    group.hidden = shownInGroup === 0;
    // A filter opens the groups it found something in.
    if (words.length > 0 && shownInGroup > 0) group.open = true;
    shownCount += shownInGroup;
  }
  const emptyNote = pane.querySelector<HTMLElement>(".samples-empty");
  if (emptyNote) emptyNote.hidden = shownCount > 0;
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
  button.dataset.search = `${sample.title}\n${sample.source}`;
  button.append(
    createElement("span", { class: "sample-title" }, sample.title),
    createElement("code", { class: "sample-source" }, preview));
  return button;
}
