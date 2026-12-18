import "katex/dist/katex.min.css";
import "./styles.css";
import "./frames/frames.css";
import "./samples/samples.css";
import "./automata/automata.css";

import { FramesLayout } from "./frames/frames_layout.ts";
import { FramesView, type FramePane } from "./frames/frames_view.ts";
import { NotebookView } from "./notebook/notebook_view.ts";
import { createSamplesPane } from "./samples/samples_pane.ts";
import { createButton, createElement } from "./shared/dom_helpers.ts";

const SAMPLES_PANE_WIDTH_PX = 400;

const notebook = new NotebookView();
const workspace = createElement("div", { class: "workspace" });
document.body.append(notebook.topBar, workspace);

// Notebook in the first frame, Samples against the right edge. Neither pane closes.
const layout = new FramesLayout<FramePane>();
const frames = new FramesView(workspace, layout, {
  requestNewTab: () => undefined,
  describeEmptyFrame: () => "",
});
layout.addPane(layout.findPrimaryFrame(), { title: "Notebook", element: notebook.element, closable: false });
const samplesPane = layout.addPaneAgainstEdge("right", SAMPLES_PANE_WIDTH_PX / workspace.clientWidth,
  { title: "Samples", element: createSamplesPane((source, whenDone) => notebook.addCell(source, whenDone)), closable: false });
frames.renderWorkspace();

notebook.topBar.append(createButton("Samples", "button", () => frames.focusFramePane(samplesPane), "Show the Samples pane"));
notebook.startNotebook();
