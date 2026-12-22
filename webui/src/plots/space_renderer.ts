// Draws the scenes of 3D plots with WebGL2. A scene is plain numbers: the renderer copies them to
// the graphics card the first time it draws them, and keeps them there until releaseItem.

import { buildProgram } from "../shared/gl_program.ts";
import { decodeColor, readHexColor } from "./color_scale.ts";
import { PANEL_COLOR } from "./plot_colors.ts";
import type { SpaceCamera, Vector } from "./space_math.ts";
import { LINE_FRAGMENT_SHADER, LINE_VERTEX_SHADER, SURFACE_FRAGMENT_SHADER, SURFACE_VERTEX_SHADER } from "./space_shaders.ts";
import { VOLUME_FRAGMENT_SHADER, VOLUME_VERTEX_SHADER } from "./volume_shaders.ts";

/** Triangles, seen from both sides. */
export interface SurfaceItem {
  positions: Float32Array;
  normals: Float32Array;
  /** Linear colors of the corners, which multiply `color`. */
  tints: Float32Array | null;
  triangles: Uint32Array;
  color: string;
  shine: string;
  /** The box that cuts it. */
  clip: Vector | null;
}

/** Each pair of positions is a line. */
export interface LineItem { positions: Float32Array; color: string }

/** Numbers that a shader reads between its points. */
export interface TextureItem {
  kind: "colors" | "field";
  sides: Vector;
  texels: Uint8Array | Float32Array;
}

export interface VolumeItem {
  field: TextureItem;
  colors: TextureItem;
  halfSize: Vector;
  hasBothSides: boolean;
  mode: number;
  cuts: Vector;
  level: number;
}

export interface SpaceScene { lines: LineItem[]; surfaces: SurfaceItem[]; volume: VolumeItem | null }

/** From where the lights shine, in the directions of the picture: they follow the camera, so the visible side is never dark. */
const MAIN_LIGHT: Vector = [-1.2, 1.6, 2];
/** From the side, so that the part away from the main light still shows its shape. */
const SIDE_LIGHT: Vector = [2.5, -1, 0.4];
const VOLUME_LIGHT: Vector = [-0.5, 0.65, 0.8];
const NO_CLIP: Vector = [1e9, 1e9, 1e9];
/** The corners of a box as one strip of triangles. */
const BOX_STRIP_LENGTH = 14;

interface Shape { array: WebGLVertexArrayObject; buffers: WebGLBuffer[] }

/** A program, with the places of its uniforms. */
class ShaderProgram {
  private readonly program: WebGLProgram;
  private readonly places = new Map<string, WebGLUniformLocation | null>();

  constructor(private readonly gl: WebGL2RenderingContext, vertexSource: string, fragmentSource: string) {
    this.program = buildProgram(gl, vertexSource, fragmentSource);
  }

  useProgram(): void {
    this.gl.useProgram(this.program);
  }

  setVector(name: string, vector: Vector): void {
    this.gl.uniform3f(this.findPlace(name), ...vector);
  }

  setMatrix(name: string, matrix: Float32Array): void {
    this.gl.uniformMatrix4fv(this.findPlace(name), false, matrix);
  }

  setNumber(name: string, value: number): void {
    this.gl.uniform1f(this.findPlace(name), value);
  }

  setInteger(name: string, value: number): void {
    this.gl.uniform1i(this.findPlace(name), value);
  }

  private findPlace(name: string): WebGLUniformLocation | null {
    let place = this.places.get(name);
    if (place === undefined) this.places.set(name, place = this.gl.getUniformLocation(this.program, name));
    return place;
  }
}

export class SpaceRenderer {
  private readonly canvas = document.createElement("canvas");
  private readonly gl: WebGL2RenderingContext;
  private readonly surfaceProgram: ShaderProgram;
  private readonly lineProgram: ShaderProgram;
  /** Most sheets have no volume, and its shader is long. */
  private volumeProgram: ShaderProgram | null = null;
  private readonly boxArray: WebGLVertexArrayObject;
  private readonly shapes = new WeakMap<SurfaceItem | LineItem, Shape>();
  private readonly textures = new WeakMap<TextureItem, WebGLTexture>();

  constructor(forgetRenderer: () => void) {
    const gl = this.canvas.getContext("webgl2", { alpha: false, antialias: true, preserveDrawingBuffer: true });
    if (!gl) throw new Error("3D plots need WebGL2, which this browser does not offer");
    this.gl = gl;
    // The next drawing starts again with a new renderer.
    this.canvas.addEventListener("webglcontextlost", forgetRenderer);
    this.surfaceProgram = new ShaderProgram(gl, SURFACE_VERTEX_SHADER, SURFACE_FRAGMENT_SHADER);
    this.lineProgram = new ShaderProgram(gl, LINE_VERTEX_SHADER, LINE_FRAGMENT_SHADER);
    this.boxArray = gl.createVertexArray();
    // The tint of surfaces without tints.
    gl.vertexAttrib3f(2, 1, 1, 1);
    gl.depthFunc(gl.LEQUAL);
    gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }

  /** The picture stays in the canvas until the next call. Sizes are in pixels of the screen. */
  drawScene(scene: SpaceScene, camera: SpaceCamera, width: number, height: number): HTMLCanvasElement {
    const { gl, canvas } = this;
    if (canvas.width !== width) canvas.width = width;
    if (canvas.height !== height) canvas.height = height;
    gl.viewport(0, 0, gl.drawingBufferWidth, gl.drawingBufferHeight);
    const [red, green, blue] = readHexColor(PANEL_COLOR);
    gl.clearColor(red / 255, green / 255, blue / 255, 1);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST);
    const matrix = camera.createMatrix();
    this.drawLines(scene.lines, matrix);
    this.drawSurfaces(scene.surfaces, camera, matrix);
    if (scene.volume) this.drawVolume(scene.volume, camera, matrix);
    gl.bindVertexArray(null);
    return canvas;
  }

  /** Frees the memory of the graphics card. */
  releaseItem(item: SurfaceItem | LineItem | TextureItem): void {
    if ("texels" in item) {
      this.gl.deleteTexture(this.textures.get(item) ?? null);
      this.textures.delete(item);
      return;
    }
    const shape = this.shapes.get(item);
    if (!shape) return;
    this.gl.deleteVertexArray(shape.array);
    for (const buffer of shape.buffers) this.gl.deleteBuffer(buffer);
    this.shapes.delete(item);
  }

  private drawLines(lines: LineItem[], matrix: Float32Array): void {
    this.lineProgram.useProgram();
    this.lineProgram.setMatrix("camera", matrix);
    for (const line of lines) {
      const [red, green, blue] = readHexColor(line.color);
      this.lineProgram.setVector("color", [red / 255, green / 255, blue / 255]);
      this.gl.bindVertexArray(this.getShape(line).array);
      this.gl.drawArrays(this.gl.LINES, 0, line.positions.length / 3);
    }
  }

  private drawSurfaces(surfaces: SurfaceItem[], camera: SpaceCamera, matrix: Float32Array): void {
    const program = this.surfaceProgram;
    program.useProgram();
    program.setMatrix("camera", matrix);
    program.setVector("eye", camera.eye);
    program.setVector("mainLight", turnLight(camera, MAIN_LIGHT));
    program.setVector("sideLight", turnLight(camera, SIDE_LIGHT));
    for (const surface of surfaces) {
      program.setVector("baseColor", decodeColor(readHexColor(surface.color)));
      program.setVector("shineColor", decodeColor(readHexColor(surface.shine)));
      program.setVector("halfSize", surface.clip ?? NO_CLIP);
      this.gl.bindVertexArray(this.getShape(surface).array);
      this.gl.drawElements(this.gl.TRIANGLES, surface.triangles.length, this.gl.UNSIGNED_INT, 0);
    }
  }

  /** The far sides of its box start the shader: they are always in view, also from inside the box. */
  private drawVolume(volume: VolumeItem, camera: SpaceCamera, matrix: Float32Array): void {
    const { gl } = this;
    const program = this.volumeProgram ??= new ShaderProgram(gl, VOLUME_VERTEX_SHADER, VOLUME_FRAGMENT_SHADER);
    program.useProgram();
    program.setMatrix("camera", matrix);
    program.setVector("eye", camera.eye);
    program.setVector("light", turnLight(camera, VOLUME_LIGHT));
    program.setVector("halfSize", volume.halfSize);
    program.setVector("cuts", volume.cuts);
    program.setNumber("level", volume.level);
    program.setNumber("fieldSide", volume.field.sides[0]);
    program.setInteger("hasBothSides", Number(volume.hasBothSides));
    program.setInteger("mode", volume.mode);
    program.setInteger("field", 0);
    program.setInteger("colors", 1);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.getTexture(volume.colors));
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_3D, this.getTexture(volume.field));
    gl.disable(gl.DEPTH_TEST);
    gl.enable(gl.BLEND);
    gl.enable(gl.CULL_FACE);
    gl.cullFace(gl.FRONT);
    gl.bindVertexArray(this.boxArray);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, BOX_STRIP_LENGTH);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
  }

  private getShape(item: SurfaceItem | LineItem): Shape {
    const found = this.shapes.get(item);
    if (found) return found;
    const { gl } = this;
    const shape: Shape = { array: gl.createVertexArray(), buffers: [] };
    gl.bindVertexArray(shape.array);
    const fillBuffer = (target: GLenum, numbers: Float32Array | Uint32Array) => {
      const buffer = gl.createBuffer();
      shape.buffers.push(buffer);
      gl.bindBuffer(target, buffer);
      gl.bufferData(target, numbers, gl.STATIC_DRAW);
    };
    const attributes = "triangles" in item ? [item.positions, item.normals, item.tints] : [item.positions];
    attributes.forEach((numbers, place) => {
      if (!numbers) return;
      fillBuffer(gl.ARRAY_BUFFER, numbers);
      gl.enableVertexAttribArray(place);
      gl.vertexAttribPointer(place, 3, gl.FLOAT, false, 0, 0);
    });
    if ("triangles" in item) fillBuffer(gl.ELEMENT_ARRAY_BUFFER, item.triangles);
    this.shapes.set(item, shape);
    return shape;
  }

  private getTexture(item: TextureItem): WebGLTexture {
    const found = this.textures.get(item);
    if (found) return found;
    const { gl } = this;
    const texture = gl.createTexture();
    const [width, height, depth] = item.sides;
    const target = item.kind === "field" ? gl.TEXTURE_3D : gl.TEXTURE_2D;
    gl.bindTexture(target, texture);
    // Half floats: every graphics card can blend between them.
    if (item.kind === "field") gl.texImage3D(target, 0, gl.RG16F, width, height, depth, 0, gl.RG, gl.FLOAT, item.texels);
    else gl.texImage2D(target, 0, gl.RGBA8, width, height, 0, gl.RGBA, gl.UNSIGNED_BYTE, item.texels);
    for (const name of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(target, name, gl.LINEAR);
    for (const name of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T, gl.TEXTURE_WRAP_R]) gl.texParameteri(target, name, gl.CLAMP_TO_EDGE);
    this.textures.set(item, texture);
    return texture;
  }
}

function turnLight(camera: SpaceCamera, light: Vector): Vector {
  const size = Math.hypot(...light);
  return camera.turnToSpace([light[0] / size, light[1] / size, light[2] / size]);
}

/** Browsers allow only a few WebGL contexts, so every plot shares this one and copies its picture. */
let sharedRenderer: SpaceRenderer | null = null;

export function getSharedRenderer(): SpaceRenderer {
  return sharedRenderer ??= new SpaceRenderer(() => (sharedRenderer = null));
}

/** Nothing to free before the first drawing. */
export function releaseItems(items: (SurfaceItem | LineItem | TextureItem)[]): void {
  for (const item of items) sharedRenderer?.releaseItem(item);
}
