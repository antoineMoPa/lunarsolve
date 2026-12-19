// Lets the assistant use this notebook: the page waits for the requests that the MCP server of
// `lunarsolve --web` relays (app/src/web/page_relay.rs), and answers them.

import type { CellResult } from "../engine/engine_client.ts";

const RETRY_MS = 5000;

/** A cell as the assistant reads it. The result is null until the cell ran. */
export interface CellReport { id: string; source: string; result: CellResult | null }

/** What the assistant can do with the notebook. */
export interface AssistantNotebook {
  listCellReports(): CellReport[];
  addAssistantCell(source: string): Promise<CellReport>;
  editAssistantCell(id: string, source: string): Promise<CellReport>;
  takeCellPicture(id: string): Promise<string>;
}

interface AssistantRequest { id: number; action: string; arguments: { cell?: string; source?: string } }
interface WaitReply { request?: AssistantRequest; isReplaced?: boolean }

export class AssistantConnection {
  private readonly page = crypto.randomUUID();
  private isListening = false;

  constructor(private readonly notebook: AssistantNotebook) {}

  /** The assistant uses the page that had the focus last. */
  startConnection(): void {
    window.addEventListener("focus", () => void this.listenToRequests());
    window.addEventListener("pageshow", (event) => event.persisted && void this.listenToRequests());
    window.addEventListener("pagehide", () => void postToRelay("assistant_leave", { page: this.page }, true).catch(() => undefined));
    void this.listenToRequests();
  }

  private async listenToRequests(): Promise<void> {
    if (this.isListening) return;
    this.isListening = true;
    let takesOver = true;
    try {
      for (;;) {
        const reply = (await postToRelay("assistant_wait", { page: this.page, takesOver })) as WaitReply;
        takesOver = false;
        if (reply.isReplaced) break;
        // The assistant can read the notebook while a cell runs, so the next wait starts at once.
        if (reply.request) void this.answerRequest(reply.request);
      }
    } catch {
      // lunarsolve stopped. It may start again.
      setTimeout(() => void this.listenToRequests(), RETRY_MS);
    } finally {
      this.isListening = false;
    }
  }

  private async answerRequest(request: AssistantRequest): Promise<void> {
    let answer: object;
    try {
      answer = await this.runRequest(request);
    } catch (error) {
      answer = { error: error instanceof Error ? error.message : String(error) };
    }
    await postToRelay("assistant_answer", { id: request.id, answer }).catch(() => undefined);
  }

  private async runRequest({ action, arguments: { cell = "", source = "" } }: AssistantRequest): Promise<object> {
    if (action === "read_notebook") return { cells: this.notebook.listCellReports() };
    if (action === "add_cell") return { cell: await this.notebook.addAssistantCell(source) };
    if (action === "edit_cell") return { cell: await this.notebook.editAssistantCell(cell, source), cells: this.notebook.listCellReports() };
    if (action === "view_cell") return { png: await this.notebook.takeCellPicture(cell) };
    throw new Error(`this page does not know ${action}: reload it`);
  }
}

async function postToRelay(action: string, body: object, keepalive = false): Promise<unknown> {
  const response = await fetch(`/api/${action}`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body), keepalive,
  });
  if (!response.ok) throw new Error(`the server answered ${response.status}`);
  return response.json();
}
