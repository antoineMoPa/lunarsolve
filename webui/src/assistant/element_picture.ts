// Turns a part of the page into a PNG: a copy of the element with the styles of the page goes into
// an SVG, which the browser draws on a canvas. It sees what the person sees, formulas included.

const PADDING_PX = 12;
const PIXEL_RATIO = 1.5;
/** Larger pictures are shrunk before the assistant sees them anyway. */
const MAXIMUM_SIDE_PX = 1568;
const XHTML = "http://www.w3.org/1999/xhtml";
const SVG = "http://www.w3.org/2000/svg";

let pageStyles: Promise<string> | null = null;

/** The bundle holds its fonts as data, which an SVG needs: it cannot load files. */
function loadPageStyles(): Promise<string> {
  pageStyles ??= fetch("/app.css").then((response) => response.text());
  return pageStyles;
}

/** A copy has no pixels and forgets what controls show, so both are written into it. */
function copyWithPictures(element: HTMLElement): HTMLElement {
  const copy = element.cloneNode(true) as HTMLElement;
  const copiedCanvases = copy.querySelectorAll("canvas");
  element.querySelectorAll("canvas").forEach((canvas, index) => {
    const image = document.createElement("img");
    image.className = canvas.className;
    image.style.cssText = canvas.style.cssText;
    image.style.width = `${canvas.offsetWidth}px`;
    image.style.height = `${canvas.offsetHeight}px`;
    image.src = canvas.toDataURL();
    copiedCanvases[index]?.replaceWith(image);
  });
  const copiedInputs = copy.querySelectorAll("input");
  element.querySelectorAll("input").forEach((input, index) => {
    copiedInputs[index]?.setAttribute("value", input.value);
    copiedInputs[index]?.toggleAttribute("checked", input.checked);
  });
  const copiedSelects = copy.querySelectorAll("select");
  element.querySelectorAll("select").forEach((select, index) => {
    [...(copiedSelects[index]?.options ?? [])].forEach((option, position) => option.toggleAttribute("selected", position === select.selectedIndex));
  });
  return copy;
}

/** Returns a PNG in base64. */
export async function takeElementPicture(element: HTMLElement): Promise<string> {
  const contentWidth = element.offsetWidth;
  const contentHeight = element.offsetHeight;
  if (contentWidth === 0 || contentHeight === 0) throw new Error("this cell shows nothing, or the notebook pane is hidden");
  const width = contentWidth + 2 * PADDING_PX;
  const height = contentHeight + 2 * PADDING_PX;

  const styles = document.createElementNS(XHTML, "style");
  // Scrollbars would cover small formulas, and nobody can scroll a picture.
  styles.textContent = `${await loadPageStyles()}\n* { scrollbar-width: none; }`;
  const frame = document.createElementNS(XHTML, "div") as HTMLElement;
  const { font, color, backgroundColor } = getComputedStyle(document.body);
  Object.assign(frame.style, { font, color, backgroundColor, width: `${width}px`, height: `${height}px`, padding: `${PADDING_PX}px` });
  frame.append(copyWithPictures(element));
  const content = document.createElementNS(SVG, "foreignObject");
  content.setAttribute("width", "100%");
  content.setAttribute("height", "100%");
  content.append(styles, frame);
  const svg = document.createElementNS(SVG, "svg");
  svg.setAttribute("width", String(width));
  svg.setAttribute("height", String(height));
  svg.append(content);

  const image = new Image();
  // A data address: a canvas that drew an SVG from a blob address cannot be read.
  image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(new XMLSerializer().serializeToString(svg))}`;
  await image.decode();
  const scale = Math.min(PIXEL_RATIO, MAXIMUM_SIDE_PX / Math.max(width, height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.round(width * scale));
  canvas.height = Math.max(1, Math.round(height * scale));
  canvas.getContext("2d")!.drawImage(image, 0, 0, canvas.width, canvas.height);
  return canvas.toDataURL("image/png").replace(/^.*?,/, "");
}
