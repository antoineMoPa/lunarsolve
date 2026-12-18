// The notebook runs from top to bottom. Changing a cell runs every cell again in a new session,
// so the page always shows what its code gives.

import { CellView } from "./cell_view.ts";
import type { SymbolDoc } from "../engine/engine_client.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { SessionEndedError, type Engine, type EngineSession } from "../engine/engine_client.ts";
import { createEngine } from "../engine/engine_choice.ts";
import { chooseProgramFile, downloadCells, readStoredCells, storeCells } from "./notebook_files.ts";
import { SourceInput } from "./source_input.ts";

/** help derive or help(derive): the Docs pane shows the name too. */
const HELP_COMMAND = /^help[\s(]+([\p{L}_][\p{L}\p{N}_]*)\s*\)?$/u;

export class NotebookView {
  /** The scrolling notebook pane. */
  readonly element: HTMLElement;
  readonly topBar: HTMLElement;
  private readonly cellList = createElement("div", { class: "cells" });
  private readonly hint = createElement("div", { class: "input-hint" }, "Enter runs, Shift+Enter adds a line. Write help to see what exists.");
  private readonly notice = createElement("div", { class: "notice", role: "alert", hidden: "" });
  private readonly stopButton = createButton("Stop", "button stop-button", () => this.stopRunning());
  private readonly input: SourceInput;
  private readonly scroller: HTMLElement;
  private cells: CellView[] = [];
  private readonly engine: Engine = createEngine();
  private session: EngineSession | null = null;
  /** Said after the running job, which hides the notice. */
  private noticeAfterJob: string | null = null;
  /** Work waits for the work before it. */
  private lastJob: Promise<void> = Promise.resolve();
  /** A newer run of the whole notebook makes the older one useless. */
  private runNumber = 0;
  private runningJobCount = 0;
  private recalledIndex: number | null = null;
  private draft = "";

  /** `openSymbolDoc` gets the names that a click in a cell lands on. */
  constructor(private readonly openSymbolDoc: (name: string) => void) {
    this.input = new SourceInput("", "New code", {
      runSource: (source) => this.addCell(source),
      recallSource: (direction, current) => this.recallSource(direction, current),
      openSymbolDoc,
    });
    this.topBar = createElement("header", { class: "top-bar" },
      createElement("span", { class: "app-name" }, "lunarsolve"),
      this.stopButton,
      createButton("Clear", "button", () => this.startNewNotebook(), "Remove every cell and forget everything"),
      createButton("Open", "button", () => void this.openFile(), "Open a .math file"),
      createButton("Save", "button", () => downloadCells(this.listSources()), "Save as a .math file"));
    this.scroller = createElement("main", { class: "notebook" },
      this.notice, this.cellList,
      createElement("div", { class: "new-input" }, this.input.element),
      this.hint);
    this.element = this.scroller;
    this.stopButton.hidden = true;
  }

  /** Asks the engine for the documentation, before the cells run if it comes first. */
  loadDocs(receiveDocs: (docs: SymbolDoc[]) => void, reportFailure: (message: string) => void): void {
    this.startJob(async () => {
      try {
        receiveDocs(await (await this.prepareSession()).listDocs());
      } catch (error) {
        reportFailure(error instanceof Error ? error.message : String(error));
      }
    });
  }

  startNotebook(): void {
    this.replaceCells(readStoredCells());
    this.input.focusEnd();
  }

  private listSources(): string[] {
    return this.cells.map((cell) => cell.source);
  }

  private replaceCells(sources: string[]): void {
    for (const cell of this.cells) cell.clearOutputs();
    this.cells = sources.map((source) => this.createCell(source));
    this.cellList.replaceChildren(...this.cells.map((cell) => cell.element));
    this.runWholeNotebook();
  }

  private createCell(source: string): CellView {
    return new CellView(source, {
      changeCell: (cell, changed) => void this.changeCell(cell, changed),
      removeCell: (cell) => this.removeCell(cell),
      addCell: (source) => this.addCell(source),
      openSymbolDoc: this.openSymbolDoc,
    });
  }

  private startNewNotebook(): void {
    if (this.cells.length > 0 && !confirm("Start an empty notebook? This removes every cell.")) return;
    this.replaceCells([]);
    this.input.focusEnd();
  }

  private async openFile(): Promise<void> {
    const program = await chooseProgramFile();
    if (program === null) return;
    if (this.cells.length > 0 && !confirm("Replace the notebook with this file?")) return;
    this.startJob(async () => {
      const cells = await (await this.prepareSession()).splitIntoCells(program);
      this.replaceCells(cells);
    });
  }

  /** Runs the source as a new cell at the end of the notebook. A placeholder shows it at once. */
  addCell(source: string, whenDone?: () => void): void {
    if (source.trim() === "") return whenDone?.();
    const run = this.runNumber;
    const placeholder = createPendingCell(source);
    this.cellList.append(placeholder);
    this.scroller.scrollTo({ top: this.scroller.scrollHeight });
    let isHandedOver = false;
    this.startJob(async () => {
      try {
        await this.runAddedCell(source, run, whenDone, () => (isHandedOver = true));
      } finally {
        placeholder.remove();
        if (!isHandedOver) whenDone?.();
      }
    }, () => this.runWholeNotebook());
  }

  private async runAddedCell(source: string, run: number, whenDone: (() => void) | undefined, handOver: () => void): Promise<void> {
    const session = await this.prepareSession();
    const result = await session.runCell(source, true);
    // A newer run of the notebook started: add the cell to that one.
    if (run !== this.runNumber) {
      handOver();
      return this.addCell(source, whenDone);
    }
    if (result === null) {
      this.input.setSource(source);
      this.input.focusEnd();
      return this.input.insertNewLine();
    }
    const cell = this.createCell(source);
    this.cells.push(cell);
    this.cellList.append(cell.element);
    cell.showResult(result, session);
    const helpedName = HELP_COMMAND.exec(source.trim())?.[1];
    if (helpedName) this.openSymbolDoc(helpedName);
    if (this.input.getSource() === source) this.input.setSource("");
    this.recalledIndex = null;
    this.saveCells();
    this.scroller.scrollTo({ top: this.scroller.scrollHeight });
  }

  private async changeCell(cell: CellView, source: string): Promise<void> {
    if (source.trim() === "") return this.removeCell(cell);
    cell.changeSource(source.trimEnd());
    this.runWholeNotebook();
  }

  private removeCell(cell: CellView): void {
    cell.clearOutputs();
    cell.element.remove();
    this.cells = this.cells.filter((other) => other !== cell);
    this.runWholeNotebook();
  }

  private saveCells(): void {
    storeCells(this.listSources());
    this.hint.hidden = this.cells.length > 0;
  }

  private async prepareSession(): Promise<EngineSession> {
    this.session ??= await this.engine.openSession();
    return this.session;
  }

  private runWholeNotebook(): void {
    this.saveCells();
    const run = ++this.runNumber;
    // A program that still runs belongs to the older version of the notebook.
    const oldSession = this.session;
    this.session = null;
    void oldSession?.closeSession().catch(() => undefined);
    const waiting = [...this.cells];
    for (const cell of waiting) cell.markWaiting(true);
    this.startJob(async () => {
      for (const cell of waiting) {
        if (run !== this.runNumber) return;
        const session = await this.prepareSession();
        const result = await session.runCell(cell.source, false);
        if (run !== this.runNumber || result === null) return;
        cell.showResult(result, session);
        if (result.error?.message === "stopped") break;
      }
      for (const cell of waiting) cell.markWaiting(false);
    });
  }

  private startJob(work: () => Promise<void>, recover?: () => void): void {
    this.lastJob = this.lastJob.then(async () => {
      this.runningJobCount += 1;
      const showStop = setTimeout(() => (this.stopButton.hidden = false), 300);
      const run = this.runNumber;
      try {
        await work();
        this.notice.hidden = true;
        if (this.noticeAfterJob !== null) this.showNotice(this.noticeAfterJob);
        this.noticeAfterJob = null;
      } catch (error) {
        // A newer run closed the session on purpose.
        if (run !== this.runNumber) return;
        this.session = null;
        if (error instanceof SessionEndedError && recover) recover();
        else this.showNotice(error instanceof Error ? error.message : String(error));
      } finally {
        clearTimeout(showStop);
        this.runningJobCount -= 1;
        if (this.runningJobCount === 0) this.stopButton.hidden = true;
      }
    });
  }

  private showNotice(message: string): void {
    this.notice.textContent = message;
    this.notice.hidden = false;
    this.scroller.scrollTo({ top: 0 });
  }

  private stopRunning(): void {
    const session = this.session;
    if (session?.resetsOnStop) {
      // The next cell starts in a fresh session.
      this.noticeAfterJob = "Stopped. The variables were reset: run the notebook again.";
      this.session = null;
    }
    void session?.stopProgram().catch(() => undefined);
  }

  private recallSource(direction: -1 | 1, current: string): string | null {
    const sources = this.listSources();
    if (this.recalledIndex === null) {
      if (direction === 1 || sources.length === 0) return null;
      this.draft = current;
    }
    const index = (this.recalledIndex ?? sources.length) + direction;
    if (index < 0) return null;
    if (index >= sources.length) {
      this.recalledIndex = null;
      return this.draft;
    }
    this.recalledIndex = index;
    return sources[index] ?? null;
  }
}

function createPendingCell(source: string): HTMLElement {
  return createElement("div", { class: "pending-cell", "aria-busy": "true" },
    createElement("div", { class: "source-box" }, createElement("code", { class: "pending-source" }, source)),
    createElement("div", { class: "pending-note" }, "Running…"));
}
