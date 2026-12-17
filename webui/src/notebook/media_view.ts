import { createElement } from "../shared/dom_helpers.ts";
import type { ImageDescription, SoundDescription } from "../engine/engine_client.ts";

const DISPLAY_MINIMUM_SIDE = 160;

function decodeBase64(text: string): Uint8Array<ArrayBuffer> {
  const binary = atob(text);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index++) bytes[index] = binary.charCodeAt(index);
  return bytes;
}

/** Draws the pixels on a canvas, then scales it up without smoothing. */
export function createImageView(image: ImageDescription): HTMLElement {
  const { width, height, channels } = image;
  const pixels = decodeBase64(image.pixels);
  const canvas = createElement("canvas", { class: "output-image", role: "img", "aria-label": `Image ${width} by ${height}` });
  canvas.width = width;
  canvas.height = height;
  const data = new ImageData(width, height);
  for (let index = 0; index < width * height; index++) {
    const source = index * channels;
    for (let channel = 0; channel < 3; channel++) data.data[index * 4 + channel] = pixels[source + (channels === 3 ? channel : 0)] ?? 0;
    data.data[index * 4 + 3] = 255;
  }
  canvas.getContext("2d")!.putImageData(data, 0, 0);
  const scale = Math.max(1, Math.floor(DISPLAY_MINIMUM_SIDE / Math.min(width, height)));
  canvas.style.width = `${width * scale}px`;
  canvas.style.height = `${height * scale}px`;
  return createElement("div", { class: "output-media" }, canvas, createElement("div", { class: "media-caption" }, `${width}×${height}`));
}

/** An audio player on the WAV file that the engine built. */
export function createSoundView(sound: SoundDescription): HTMLElement {
  const player = createElement("audio", { controls: "", preload: "auto", src: `data:audio/wav;base64,${sound.wav}` });
  const seconds = (sound.count / sound.rate).toFixed(2);
  return createElement("div", { class: "output-media" }, player, createElement("div", { class: "media-caption" }, `${sound.count} samples, ${sound.rate} Hz, ${seconds} s`));
}
