// The shaders of the Game of Life. One texel is one cell: 255 in the red channel when alive.
// The world is a torus, so the edges wrap around.

/** Reads the cells of the old texture and writes the next generation. */
export const LIFE_STEP_SHADER = `#version 300 es
precision highp float;
precision highp int;
uniform sampler2D u_cells;
uniform ivec2 u_size;
// Bit n is set when n live neighbours give birth to a cell, or keep a cell alive.
uniform int u_birth;
uniform int u_survive;
out vec4 out_color;

int readCell(ivec2 position) {
  ivec2 wrapped = (position + u_size) % u_size;
  return texelFetch(u_cells, wrapped, 0).r > 0.5 ? 1 : 0;
}

void main() {
  ivec2 here = ivec2(gl_FragCoord.xy);
  int neighbours = 0;
  for (int dy = -1; dy <= 1; dy++) {
    for (int dx = -1; dx <= 1; dx++) {
      if (dx != 0 || dy != 0) neighbours += readCell(here + ivec2(dx, dy));
    }
  }
  bool isAlive = readCell(here) == 1;
  int rule = isAlive ? u_survive : u_birth;
  float next = ((rule >> neighbours) & 1) == 1 ? 1.0 : 0.0;
  out_color = vec4(next, next, next, 1.0);
}`;

/** Draws the world in the middle of the canvas, one square of whole pixels for each cell. */
export const LIFE_DRAW_SHADER = `#version 300 es
precision highp float;
precision highp int;
uniform sampler2D u_cells;
uniform ivec2 u_size;
uniform vec2 u_canvas;
uniform vec3 u_alive;
uniform vec3 u_dead;
uniform vec3 u_background;
out vec4 out_color;

void main() {
  float cellPixels = max(1.0, floor(min(u_canvas.x / float(u_size.x), u_canvas.y / float(u_size.y))));
  vec2 world = vec2(u_size) * cellPixels;
  vec2 position = gl_FragCoord.xy - (u_canvas - world) * 0.5;
  if (position.x < 0.0 || position.y < 0.0 || position.x >= world.x || position.y >= world.y) {
    out_color = vec4(u_background, 1.0);
    return;
  }
  ivec2 cell = ivec2(floor(position / cellPixels));
  bool isAlive = texelFetch(u_cells, cell, 0).r > 0.5;
  // A thin gap between cells when they are big enough to show one.
  vec2 inside = fract(position / cellPixels);
  float gap = cellPixels >= 6.0 && (inside.x < 0.08 || inside.y < 0.08) ? 0.55 : 1.0;
  out_color = vec4((isAlive ? u_alive : u_dead) * gap, 1.0);
}`;
