// The shaders of the surfaces, the points and segments, and the lines of 3D plots.

export const SURFACE_VERTEX_SHADER = `#version 300 es
layout(location = 0) in vec3 position;
layout(location = 1) in vec3 normal;
/** White without colors of their own. */
layout(location = 2) in vec3 color;
uniform mat4 camera;
out vec3 spot;
out vec3 direction;
out vec3 tint;
void main() {
  spot = position;
  direction = normal;
  tint = color;
  gl_Position = camera * vec4(position, 1.0);
}`;

/** Blinn-Phong with two lights, in linear colors. */
export const SURFACE_FRAGMENT_SHADER = `#version 300 es
precision highp float;
in vec3 spot;
in vec3 direction;
in vec3 tint;
out vec4 result;
uniform vec3 eye;
uniform vec3 baseColor;
uniform vec3 shineColor;
/** Nothing shows beyond it. */
uniform vec3 halfSize;
uniform vec3 mainLight;
uniform vec3 sideLight;

const float PI = 3.141592653589793;
const float SHININESS = 35.0;
const float AMBIENT = 0.8;
const float MAIN_STRENGTH = 2.1;
const float SIDE_STRENGTH = 0.7;

/** What a light adds, where the surface has that color. */
vec3 addLight(vec3 light, float strength, vec3 normal, vec3 view, vec3 color) {
  vec3 middle = normalize(light + view);
  float facing = clamp(dot(view, middle), 0.0, 1.0);
  // Schlick: at a flat angle everything shines.
  float fresnel = exp2((-5.55473 * facing - 6.98316) * facing);
  vec3 shine = mix(shineColor, vec3(1.0), fresnel) * 0.25 * (SHININESS * 0.5 + 1.0) * pow(clamp(dot(normal, middle), 0.0, 1.0), SHININESS);
  return clamp(dot(normal, light), 0.0, 1.0) * strength * (color + shine) / PI;
}

vec3 encodeColor(vec3 linear) {
  return mix(pow(linear, vec3(1.0 / 2.4)) * 1.055 - 0.055, linear * 12.92, vec3(lessThanEqual(linear, vec3(0.0031308))));
}

void main() {
  if (any(greaterThan(abs(spot), halfSize))) discard;
  vec3 normal = normalize(direction) * (gl_FrontFacing ? 1.0 : -1.0);
  vec3 view = normalize(eye - spot);
  vec3 color = baseColor * tint;
  vec3 light = color * AMBIENT / PI
    + addLight(mainLight, MAIN_STRENGTH, normal, view, color)
    + addLight(sideLight, SIDE_STRENGTH, normal, view, color);
  result = vec4(encodeColor(light), 1.0);
}`;

export const LINE_VERTEX_SHADER = `#version 300 es
layout(location = 0) in vec3 position;
uniform mat4 camera;
void main() { gl_Position = camera * vec4(position, 1.0); }`;

export const LINE_FRAGMENT_SHADER = `#version 300 es
precision highp float;
uniform vec3 color;
out vec4 result;
void main() { result = vec4(color, 1.0); }`;
