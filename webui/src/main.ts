import "katex/dist/katex.min.css";
import "./styles.css";
import "./frames/frames.css";
import "./samples/samples.css";
import "./automata/automata.css";
import "./docs/docs.css";
import "./quantum/quantum.css";
import "./circuits/circuits.css";
import "./geometry/geometry.css";
import "./assistant/assistant.css";

import { AssistantConnection } from "./assistant/assistant_connection.ts";
import { trackDrawingFrames } from "./assistant/drawing_frames.ts";
import { FramesLayout, type Id } from "./frames/frames_layout.ts";
import { FramesView, type FramePane } from "./frames/frames_view.ts";
import { DocsPane } from "./docs/docs_pane.ts";
import { NotebookView } from "./notebook/notebook_view.ts";
import { createSamplesPane } from "./samples/samples_pane.ts";
import { createButton, createElement } from "./shared/dom_helpers.ts";

declare const ENGINE_KIND: "http" | "wasm";

const SAMPLES_PANE_WIDTH_PX = 400;

// Before any plot draws.
trackDrawingFrames();

const docsPane = new DocsPane((source) => notebook.addCell(source));
const notebook = new NotebookView((name) => {
  if (docsPane.showSymbol(name)) showSidePane(docsTab);
});
const workspace = createElement("div", { class: "workspace" });
document.body.append(notebook.topBar, workspace);

// Notebook in the first frame, Samples and Docs against the right edge. Samples and Docs close;
// their top bar buttons open them again.
const layout = new FramesLayout<FramePane>();
const frames = new FramesView(workspace, layout, {
  requestNewTab: () => undefined,
  describeEmptyFrame: () => "",
});

interface SidePane {
  id: Id | null;
  pane: FramePane;
}
const samplesTab: SidePane = {
  id: null,
  pane: { title: "Samples", element: createSamplesPane((source, whenDone) => notebook.addCell(source, whenDone)), closable: true },
};
const docsTab: SidePane = { id: null, pane: { title: "Docs", element: docsPane.element, closable: true } };
const sideTabs = [samplesTab, docsTab];

/** Opens a side pane beside the other one, or against the right edge when neither is open. */
function openSidePane(side: SidePane): void {
  if (side.id !== null && layout.panes.has(side.id)) return;
  const openSibling = sideTabs.find((other) => other !== side && other.id !== null && layout.panes.has(other.id));
  const siblingFrame = openSibling?.id != null ? layout.findFrameOfPane(openSibling.id) : null;
  side.id = siblingFrame !== null
    ? layout.addPane(siblingFrame, side.pane)
    : layout.addPaneAgainstEdge("right", SAMPLES_PANE_WIDTH_PX / workspace.clientWidth, side.pane);
}

/** Opens a side pane if closed and brings it forward. */
function showSidePane(side: SidePane): void {
  openSidePane(side);
  frames.focusFramePane(side.id!);
}

layout.addPane(layout.findPrimaryFrame(), { title: "Notebook", element: notebook.element, closable: false });
openSidePane(samplesTab);
openSidePane(docsTab);
layout.focusPane(samplesTab.id!);
frames.renderWorkspace();

notebook.topBar.append(createButton("Samples", "button", () => showSidePane(samplesTab), "Show the Samples pane"));
notebook.topBar.append(createButton("Docs", "button", () => showSidePane(docsTab), "Show the documentation of the functions"));
notebook.loadDocs((docs) => docsPane.setDocs(docs), (message) => docsPane.showLoadFailure(message));
notebook.startNotebook();

// The static page has no server, so nothing can relay the assistant there.
if (ENGINE_KIND === "http") {
  new AssistantConnection(notebook).startConnection();
}
