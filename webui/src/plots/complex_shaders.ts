// The GLSL programs of complex plots. The server sends the formula as a vec2 expression.

import type { PlotDescription } from "../engine/engine_client.ts";

export const VERTEX_SHADER = `#version 300 es
in vec2 corner;
void main() { gl_Position = vec4(corner, 0.0, 1.0); }`;

const FRAGMENT_START = `#version 300 es
precision highp float;
uniform vec2 uCenter;
uniform float uUnitsPerPixel;
uniform vec2 uResolution;
uniform int uIterations;
uniform float uTime;
out vec4 outColor;
`;

const COMMON_FUNCTIONS = `
vec3 convertHueToColor(float hue, float saturation, float value) {
  vec3 channels = clamp(abs(fract(hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
  return value * mix(vec3(1.0), channels, saturation);
}
vec2 locatePixel() { return uCenter + (gl_FragCoord.xy - 0.5 * uResolution) * uUnitsPerPixel; }
`;

/** Hue is the angle of the value. Brightness rings follow its size, and zeros are dark. */
const DOMAIN_COLORING = `
void main() {
  vec2 value = formula(locatePixel(), vec2(0.0));
  float size = length(value);
  if (isnan(size) || isinf(size)) { outColor = vec4(vec3(0.18), 1.0); return; }
  float hue = atan(value.y, value.x) / 6.28318530718;
  float rings = 0.5 + 0.5 * cos(6.28318530718 * log2(size + 1e-30));
  float brightness = mix(0.62, 1.0, rings) * pow(size / (size + 0.05), 0.35);
  outColor = vec4(convertHueToColor(hue, 0.82, brightness), 1.0);
}`;

/** Escape time with a smooth count, so that the bands blend. */
const ESCAPE_TIME = (isJulia: boolean) => `
void main() {
  vec2 pixel = locatePixel();
  vec2 z = ${isJulia ? "pixel" : "vec2(0.0)"};
  vec2 c = ${isJulia ? "vec2(0.0)" : "pixel"};
  float count = -1.0;
  bool hasEscaped = false;
  for (int step = 0; step < 5000; step++) {
    if (step >= uIterations) break;
    z = formula(z, c);
    float size = dot(z, z);
    if (!(size < 65536.0)) {
      count = max(float(step) + 1.0 - log2(max(0.5 * log2(size), 1e-30)), 0.0);
      hasEscaped = true;
      break;
    }
  }
  if (!hasEscaped) { outColor = vec4(0.02, 0.02, 0.05, 1.0); return; }
  float position = log2(count + 1.0) * 0.6;
  vec3 color = 0.5 + 0.5 * cos(6.28318530718 * (position + vec3(0.0, 0.1, 0.2)) + vec3(4.4, 4.9, 5.4));
  outColor = vec4(color, 1.0);
}`;

/** Returns null for a plot without a formula for the graphics card. */
export function buildFragmentShader(plot: PlotDescription): string | null {
  const item = plot.items[0];
  if (!item?.glsl || plot.shaderHelpers === undefined) return null;
  const formula = `\nvec2 formula(vec2 v0, vec2 v1) { return ${item.glsl}; }\n`;
  const main = plot.shape === "fractal" ? ESCAPE_TIME(item.isJulia === true) : DOMAIN_COLORING;
  return FRAGMENT_START + plot.shaderHelpers + COMMON_FUNCTIONS + formula + main;
}
