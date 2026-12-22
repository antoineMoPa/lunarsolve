import "katex/dist/katex.min.css";
import "./styles.css";
import "./notebook/outputs.css";
import "./frames/frames.css";
import "./samples/samples.css";
import "./automata/automata.css";
import "./docs/docs.css";
import "./quantum/quantum.css";
import "./circuits/circuits.css";
import "./geometry/geometry.css";
import "./assistant/assistant.css";
import "./sliders/sliders.css";
import "./search/search.css";
// Last: they change the others.
import "./phone/phone.css";
import "./text/text.css";

import { AssistantConnection } from "./assistant/assistant_connection.ts";
import { trackDrawingFrames } from "./assistant/drawing_frames.ts";
import { FramesLayout, type Id } from "./frames/frames_layout.ts";
import { FramesView, type FramePane } from "./frames/frames_view.ts";
import { DocsPane } from "./docs/docs_pane.ts";
import { NotebookView } from "./notebook/notebook_view.ts";
import { KeyStrip } from "./phone/key_strip.ts";
import { PhoneLayout, watchPhoneScreen } from "./phone/phone_layout.ts";
import { createSamplesPane } from "./samples/samples_pane.ts";
import { createButton, createElement } from "./shared/dom_helpers.ts";

declare const ENGINE_KIND: "http" | "wasm";

const SAMPLES_PANE_WIDTH_PX = 400;

// Before any plot draws.
trackDrawingFrames();

const docsPane = new DocsPane((source) => runFromSidePane(source));
const notebook = new NotebookView((name) => {
  // On a phone a sheet would cover the cell that the person touched: Docs shows the name when it opens.
  if (docsPane.showSymbol(name) && !phone.isShown) showSidePane(docsTab);
});
const workspace = createElement("div", { class: "workspace" });
const keyStrip = new KeyStrip(notebook.element.querySelector<HTMLTextAreaElement>(".new-input textarea")!);
const phone = new PhoneLayout(notebook.element, keyStrip);
document.body.append(notebook.topBar, workspace, phone.element);

function runFromSidePane(source: string, whenDone?: () => void): void {
  // The answer is under the sheet.
  if (phone.isShown) phone.closeSheet();
  notebook.addProgram(source, whenDone);
}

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
  pane: { title: "Samples", element: createSamplesPane(runFromSidePane), closable: true },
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
  if (phone.isShown) return phone.openSheet(side.pane);
  openSidePane(side);
  frames.focusFramePane(side.id!);
}

layout.addPane(layout.findPrimaryFrame(), { title: "Notebook", element: notebook.element, closable: false });

let hasOpenedSidePanes = false;
function showFrames(): void {
  phone.hideChat();
  workspace.hidden = false;
  // Their width is a share of the workspace, which has no width on a phone.
  if (!hasOpenedSidePanes) {
    openSidePane(samplesTab);
    openSidePane(docsTab);
    layout.focusPane(samplesTab.id!);
    hasOpenedSidePanes = true;
  }
  frames.renderWorkspace();
}

watchPhoneScreen((isPhone) => {
  if (!isPhone) return showFrames();
  workspace.hidden = true;
  phone.showChat();
});

notebook.topBar.append(createButton("Samples", "button", () => showSidePane(samplesTab), "Show the Samples pane"));
// The static build carries the docs site under docs/. The local server has none, so it links to the published one.
const DOCS_SITE_URL = ENGINE_KIND === "wasm" ? "docs/" : "https://antoinemopa.github.io/lunarsolve/docs/";
const docsLink = createElement("a", { class: "button", href: DOCS_SITE_URL, title: "Open the documentation site", ...(ENGINE_KIND === "wasm" ? {} : { target: "_blank", rel: "noopener" }) }, "Docs");
// A phone keeps its Docs sheet: the functions are a tap away, and an example runs in the notebook.
docsLink.addEventListener("click", (event) => {
  if (!phone.isShown) return;
  event.preventDefault();
  showSidePane(docsTab);
});
notebook.topBar.append(docsLink);
notebook.loadDocs((docs) => {
  docsPane.setDocs(docs);
  keyStrip.setDocs(docs);
}, (message) => docsPane.showLoadFailure(message));
notebook.startNotebook();

// The static page has no server, so nothing can relay the assistant there.
if (ENGINE_KIND === "http") {
  new AssistantConnection(notebook).startConnection();
}
