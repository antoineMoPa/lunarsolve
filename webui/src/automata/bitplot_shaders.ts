// The shader of bitplot. The engine builds the GLSL condition from the formula: it holds only
// numbers, i, j, t, operators and the helper functions of the engine.

/** `condition` is a GLSL bool expression of the ints i, j and t. */
export function buildBitplotShader(condition: string, helpers: string): string {
  return `#version 300 es
precision highp float;
precision highp int;
uniform vec2 u_origin;
uniform float u_cells_per_pixel;
uniform float u_time;
out vec4 out_color;

${helpers}

void main() {
  vec2 cell = u_origin + gl_FragCoord.xy * u_cells_per_pixel;
  int i = int(floor(cell.x));
  int j = int(floor(cell.y));
  int t = int(u_time);
  bool isOn = ${condition};
  out_color = vec4(isOn ? vec3(0.82, 0.86, 0.95) : vec3(0.04, 0.05, 0.08), 1.0);
}`;
}
