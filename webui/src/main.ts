import "katex/dist/katex.min.css";
import "./styles.css";

import { NotebookView } from "./notebook/notebook_view.ts";

const notebook = new NotebookView();
document.body.append(notebook.element);
notebook.startNotebook();
