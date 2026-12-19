// Browsers stop drawing a page that is hidden, like when the person is in the terminal with the assistant.
// Plots, scopes and circuits draw in animation frames, so a picture of them would be empty.
// This module keeps the waiting frames and size observers, to run them when the assistant wants a picture.

const waitingFrames = new Map<number, FrameRequestCallback>();
const sizeObservers = new Set<TrackedResizeObserver>();
let pendingWorkCount = 0;

/** Rounds with nothing pending, before the drawings count as done: one drawing can ask for the next. */
const QUIET_ROUNDS = 3;
const LONGEST_DRAWING_MS = 5000;

class TrackedResizeObserver extends ResizeObserver {
  constructor(private readonly reportSizes: ResizeObserverCallback) {
    super(reportSizes);
  }

  override observe(target: Element, options?: ResizeObserverOptions): void {
    sizeObservers.add(this);
    super.observe(target, options);
  }

  override disconnect(): void {
    sizeObservers.delete(this);
    super.disconnect();
  }

  /** Our observers measure their element themselves, so they get no entries. */
  reportNow(): void {
    this.reportSizes([], this);
  }
}

/** Call it once, before anything draws. */
export function trackDrawingFrames(): void {
  const requestFrame = window.requestAnimationFrame.bind(window);
  const cancelFrame = window.cancelAnimationFrame.bind(window);
  window.requestAnimationFrame = (callback) => {
    const id = requestFrame((now) => {
      waitingFrames.delete(id);
      callback(now);
    });
    waitingFrames.set(id, callback);
    return id;
  };
  window.cancelAnimationFrame = (id) => {
    waitingFrames.delete(id);
    cancelFrame(id);
  };
  window.ResizeObserver = TrackedResizeObserver;
}

/** Counts work that a drawing waits for, like the points of a plot. */
export async function trackDrawingWork<Result>(work: Promise<Result>): Promise<Result> {
  pendingWorkCount += 1;
  try {
    return await work;
  } finally {
    pendingWorkCount -= 1;
  }
}

function runWaitingFrames(): void {
  for (const [id, callback] of [...waitingFrames]) {
    window.cancelAnimationFrame(id);
    callback(performance.now());
  }
}

/** Lets promises and messages advance. Hidden pages slow timers down, but not message channels. */
function yieldToOtherWork(): Promise<void> {
  return new Promise((resolve) => {
    const channel = new MessageChannel();
    channel.port1.onmessage = () => {
      channel.port1.close();
      resolve();
    };
    channel.port2.postMessage(null);
  });
}

/** Draws everything that waits to be drawn, even in a hidden page. */
export async function finishDrawings(): Promise<void> {
  const deadline = performance.now() + LONGEST_DRAWING_MS;
  for (const observer of [...sizeObservers]) observer.reportNow();
  for (let quietRounds = 0; quietRounds < QUIET_ROUNDS && performance.now() < deadline;) {
    runWaitingFrames();
    await yieldToOtherWork();
    if (pendingWorkCount === 0) quietRounds += 1;
  }
  runWaitingFrames();
}
