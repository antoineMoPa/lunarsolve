// The notebook runs from top to bottom. Changing a cell runs every cell again in a new session,
// so the page always shows what its code gives.

import { CellView } from "./cell_view.ts";
import type { SymbolDoc } from "../engine/engine_client.ts";
import { findPointLiteral, type PointLiteral, type PointMove } from "../geometry/point_literal.ts";
import { createButton, createElement } from "../shared/dom_helpers.ts";
import { SessionEndedError, type Engine, type EngineSession } from "../engine/engine_client.ts";
import { createEngine } from "../engine/engine_choice.ts";
import { chooseProgramFile, downloadCells, readStoredCells, storeCells } from "./notebook_files.ts";
import type { CellReport, AssistantNotebook } from "../assistant/assistant_connection.ts";
import { finishDrawings } from "../assistant/drawing_frames.ts";
import { buildSheetLink, decodeSheetHash, isSheetHash } from "./sheet_link.ts";
import { SourceInput } from "./source_input.ts";

const REPOSITORY_URL = "https://github.com/antoineMoPa/lunarsolve";

/** How long a moved point rests before the notebook runs in a new session. */
const POINT_REST_MS = 300;

/** help derive or help(derive): the Docs pane shows the name too. */
const HELP_COMMAND = /^help[\s(]+([\p{L}_][\p{L}\p{N}_]*)\s*\)?$/u;

export class NotebookView implements AssistantNotebook {
  /** The scrolling notebook pane. */
  readonly element: HTMLElement;
  readonly topBar: HTMLElement;
  private readonly cellList = createElement("div", { class: "cells" });
  private readonly hint = createElement("div", { class: "input-hint" }, "Enter runs, Shift+Enter adds a line. Write help to see what exists.");
  private readonly notice = createElement("div", { class: "notice", role: "alert", hidden: "" });
  private readonly stopButton = createButton("Stop", "button stop-button", () => this.stopRunning());
  private readonly shareButton = createButton("Share", "button", () => void this.copySheetLink(), "Copy a link that holds this notebook");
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
  /** The latest place of the point that the person moves, until a run takes it. */
  private nextPointMove: { cell: CellView; name: string; move: PointMove } | null = null;
  /** Runs the moves one after the other. Null when none is left. */
  private pointRuns: Promise<void> | null = null;
  private cleanRunTimer = 0;
  private draft = "";

  /** `openSymbolDoc` gets the names that a click in a cell lands on. */
  constructor(private readonly openSymbolDoc: (name: string) => void) {
    this.input = new SourceInput("", "New code", {
      runSource: (source) => this.addCell(source),
      recallSource: (direction, current) => this.recallSource(direction, current),
      openSymbolDoc,
    });
    this.topBar = createElement("header", { class: "top-bar" },
      createElement("a", { class: "app-name", href: REPOSITORY_URL, target: "_blank", rel: "noopener", title: "Open the GitHub repository" }, "lunarsolve"),
      this.stopButton,
      createButton("Clear", "button", () => this.startNewNotebook(), "Remove every cell and forget everything"),
      createButton("Open", "button", () => void this.openFile(), "Open a .math file"),
      createButton("Save", "button", () => downloadCells(this.listSources()), "Save as a .math file"),
      this.shareButton);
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
    const stored = readStoredCells();
    this.replaceCells(this.takeLinkedCells(stored) ?? stored);
    this.input.focusEnd();
    // A link pasted in a tab that already shows the page only changes the hash.
    window.addEventListener("hashchange", () => {
      const linked = this.takeLinkedCells(this.listSources());
      if (linked !== null) this.replaceCells(linked);
    });
  }

  /** The cells of the link in the address bar. Null if there is none, or if the person keeps their own cells. */
  private takeLinkedCells(current: string[]): string[] | null {
    if (!isSheetHash(location.hash)) return null;
    const linked = decodeSheetHash(location.hash);
    // A reload must show the later edits, not the link again.
    history.replaceState(null, "", location.pathname + location.search);
    if (linked === null) {
      // Waits for the caller to start the run of the cells, which hides the notice when it ends.
      setTimeout(() => this.startJob(async () => {
        this.noticeAfterJob = "This link is damaged: it may be cut short. Ask for a new one.";
      }));
      return null;
    }
    const isSame = JSON.stringify(linked) === JSON.stringify(current);
    if (current.length > 0 && !isSame && !confirm("Replace your notebook with the one of this link?")) return null;
    return linked;
  }

  private async copySheetLink(): Promise<void> {
    if (this.cells.length === 0) return this.showNotice("The notebook is empty: there is nothing to share.");
    const link = buildSheetLink(this.listSources());
    try {
      await navigator.clipboard.writeText(link);
    } catch {
      // The browser refused the clipboard.
      prompt("Copy this link:", link);
      return;
    }
    this.shareButton.textContent = "Link copied";
    setTimeout(() => (this.shareButton.textContent = "Share"), 2000);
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
      canMovePoint: (cell, name, at) => {
        const value = this.findCellPoint(cell, name)?.value;
        return value !== undefined && value.every((number, axis) => Math.abs(number - at[axis]!) <= 1e-9 * Math.max(1, Math.abs(number)));
      },
      movePoint: (cell, name, move) => this.movePoint(cell, name, move),
    });
  }

  /** Where a cell up to this one, the last first, gives a point as two plain numbers. */
  private findCellPoint(cell: CellView, name: string): PointLiteral | null {
    return findPointLiteral(this.listSources().slice(0, this.cells.indexOf(cell) + 1), name);
  }

  /** Moves that arrive during a run merge into one. The promise ends with the last run. */
  private movePoint(cell: CellView, name: string, move: PointMove): Promise<void> {
    const waiting = this.nextPointMove;
    // Left then up, with the arrow keys: the second move must not undo the first.
    const isSamePoint = waiting?.cell === cell && waiting.name === name;
    this.nextPointMove = { cell, name, move: isSamePoint ? { x: move.x ?? waiting.move.x, y: move.y ?? waiting.move.y } : move };
    this.pointRuns ??= this.runPointMoves().finally(() => (this.pointRuns = null));
    return this.pointRuns;
  }

  /**
   * A new session takes ten times longer than a small notebook, so the moves run in the current one. What an earlier run
   * left there could change a result, like a rule of a later cell: a run in a new session follows when the point rests.
   */
  private async runPointMoves(): Promise<void> {
    clearTimeout(this.cleanRunTimer);
    let movedCell: CellView | null = null;
    await this.waitForJobs();
    while (this.nextPointMove) {
      const { cell, name, move } = this.nextPointMove;
      this.nextPointMove = null;
      const literal = this.findCellPoint(cell, name);
      // The person changed or removed the cell meanwhile.
      if (!literal) continue;
      this.cells[literal.sourceIndex]?.movePointLiteral(literal, move);
      this.runWholeNotebook(cell, true);
      movedCell = cell;
      await this.waitForJobs();
    }
    this.scroller.style.overflowAnchor = "";
    if (movedCell) this.cleanRunTimer = window.setTimeout(() => this.runWholeNotebook(movedCell), POINT_REST_MS);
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

  listCellReports(): CellReport[] {
    return this.cells.map((cell) => cell.reportCell());
  }

  /** Unlike addCell, it leaves the input of the person alone. */
  async addAssistantCell(source: string): Promise<CellReport> {
    const cell = this.createCell(source.trimEnd());
    cell.markFromAssistant();
    cell.markWaiting(true);
    this.cells.push(cell);
    this.cellList.append(cell.element);
    this.saveCells();
    this.scroller.scrollTo({ top: this.scroller.scrollHeight });
    const run = this.runNumber;
    this.startJob(async () => {
      // A newer run of the notebook runs this cell too.
      if (run !== this.runNumber) return;
      const session = await this.prepareSession();
      const result = await session.runCell(cell.source, false);
      if (run !== this.runNumber || result === null) return;
      cell.showResult(result, session);
      this.scroller.scrollTo({ top: this.scroller.scrollHeight });
    }, () => this.runWholeNotebook());
    await this.waitForJobs();
    return cell.reportCell();
  }

  async editAssistantCell(id: string, source: string): Promise<CellReport> {
    const cell = this.findCell(id);
    cell.markFromAssistant();
    cell.changeSource(source.trimEnd());
    this.runWholeNotebook();
    await this.waitForJobs();
    return cell.reportCell();
  }

  async takeCellPicture(id: string): Promise<string> {
    const cell = this.findCell(id);
    await this.waitForJobs();
    await finishDrawings();
    return cell.takePicture();
  }

  private findCell(id: string): CellView {
    const cell = this.cells.find((cell) => cell.id === id);
    if (!cell) throw new Error(`there is no cell ${id}: read_notebook lists them`);
    return cell;
  }

  /** A job can start another one. */
  private async waitForJobs(): Promise<void> {
    let job;
    do {
      job = this.lastJob;
      await job;
    } while (job !== this.lastJob);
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

  /** `movedCell` has the picture where a point moves: it stays still on the screen, and nothing blinks. */
  private runWholeNotebook(movedCell: CellView | null = null, keepsSession = false): void {
    clearTimeout(this.cleanRunTimer);
    this.saveCells();
    const run = ++this.runNumber;
    // A program that still runs belongs to the older version of the notebook.
    if (!keepsSession) {
      const oldSession = this.session;
      this.session = null;
      void oldSession?.closeSession().catch(() => undefined);
    }
    const waiting = [...this.cells];
    for (const cell of waiting) cell.markWaiting(true, movedCell !== null);
    this.startJob(async () => {
      for (const cell of waiting) {
        if (run !== this.runNumber) return;
        const session = await this.prepareSession();
        const result = await session.runCell(cell.source, false);
        if (run !== this.runNumber || result === null) return;
        if (movedCell) this.keepCellInPlace(movedCell, () => cell.showResult(result, session, true));
        else cell.showResult(result, session);
        if (result.error?.message === "stopped") break;
      }
      for (const cell of waiting) cell.markWaiting(false);
      // Only a kept session can have ended, for example after a restart of the server.
    }, keepsSession ? () => this.runWholeNotebook(movedCell) : undefined);
  }

  /** Results above the picture can change their height. */
  private keepCellInPlace(cell: CellView, change: () => void): void {
    const oldTop = cell.measureMovingPictureTop();
    if (oldTop === null) return change();
    // The browser would correct the same shift again.
    this.scroller.style.overflowAnchor = "none";
    change();
    const newTop = cell.measureMovingPictureTop();
    if (newTop !== null) this.scroller.scrollTop += newTop - oldTop;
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
