// Walks through the box from front to back, for each pixel. `field` holds how strong each value
// is, from -1 to 1, in red, and 1 in green where there is a value.

export const VOLUME_VERTEX_SHADER = `#version 300 es
uniform mat4 camera;
uniform vec3 halfSize;
out vec3 spot;
void main() {
  // The 14 corners of a box as one strip of triangles: bit gl_VertexID tells the side along each axis.
  ivec3 sides = (ivec3(0x287a, 0x02af, 0x31e3) >> gl_VertexID) & 1;
  spot = (vec3(sides) * 2.0 - 1.0) * halfSize;
  gl_Position = camera * vec4(spot, 1.0);
}`;

export const VOLUME_FRAGMENT_SHADER = `#version 300 es
precision highp float;
precision highp sampler3D;
in vec3 spot;
out vec4 result;
uniform sampler3D field;
uniform sampler2D colors;
uniform vec3 halfSize;
uniform float fieldSide;
uniform bool hasBothSides;
/** 0 is the cloud, 1 the solid, 2 the cuts. */
uniform int mode;
/** Where the cuts are, as a point that they share. */
uniform vec3 cuts;
uniform float level;
uniform vec3 light;
uniform vec3 eye;

const int STEPS = 220;

/** The strength from -1 to 1, and whether there is a value. Points are in the middle of texels. */
vec2 readField(vec3 point) {
  vec3 place = clamp((point / halfSize + 1.0) / 2.0, 0.0, 1.0);
  vec2 found = texture(field, (place * (fieldSide - 1.0) + 0.5) / fieldSide).rg;
  return found.g > 0.5 ? vec2(found.r / found.g, 1.0) : vec2(0.0);
}

float readStrength(vec3 point) { return abs(readField(point).r); }

vec3 pickColor(float strength) {
  return texture(colors, vec2(hasBothSides ? (strength + 1.0) / 2.0 : strength, 0.5)).rgb;
}

vec3 shadeSurface(vec3 point, vec3 normal, vec3 ray) {
  vec3 facing = dot(normal, ray) > 0.0 ? -normal : normal;
  float brightness = 0.42 + 0.68 * max(0.0, dot(facing, light));
  float shine = 0.12 * pow(max(0.0, dot(reflect(ray, facing), light)), 24.0);
  return pickColor(readField(point).r) * brightness + shine;
}

void main() {
  vec3 ray = normalize(spot - eye);
  vec3 nearSides = (-sign(ray) * halfSize - eye) / ray;
  vec3 farSides = (sign(ray) * halfSize - eye) / ray;
  float start = max(0.0, max(nearSides.x, max(nearSides.y, nearSides.z)));
  float end = min(farSides.x, min(farSides.y, farSides.z));
  if (end <= start) discard;
  float size = 2.0 * length(halfSize) / float(STEPS);

  if (mode == 2) {
    // The nearest cut with a value on this ray.
    vec3 depths = (cuts - eye) / ray;
    for (int index = 0; index < 3; index++) {
      float depth = min(depths.x, min(depths.y, depths.z));
      vec2 found = readField(eye + ray * depth);
      if (depth >= start - 1e-4 && depth <= end + 1e-4 && found.g > 0.0) {
        result = vec4(pickColor(found.r), 1.0);
        return;
      }
      depths = mix(depths, vec3(1e9), vec3(equal(depths, vec3(depth))));
    }
    discard;
  }

  if (mode == 1) {
    vec3 entry = eye + ray * start;
    if (readStrength(entry) >= level) {
      // The box cuts the solid: the flat side shows the values inside.
      vec3 side = step(max(nearSides.x, max(nearSides.y, nearSides.z)) - 1e-5, nearSides);
      result = vec4(shadeSurface(entry, normalize(-side * sign(ray)), ray), 1.0);
      return;
    }
    float before = start;
    for (int index = 1; index <= STEPS; index++) {
      float after = min(end, start + size * float(index));
      if (readStrength(eye + ray * after) >= level) {
        for (int halving = 0; halving < 8; halving++) {
          float middle = (before + after) / 2.0;
          if (readStrength(eye + ray * middle) >= level) after = middle; else before = middle;
        }
        vec3 point = eye + ray * after;
        vec3 reach = 2.0 * halfSize / fieldSide;
        vec3 slope = vec3(
          readStrength(point + vec3(reach.x, 0, 0)) - readStrength(point - vec3(reach.x, 0, 0)),
          readStrength(point + vec3(0, reach.y, 0)) - readStrength(point - vec3(0, reach.y, 0)),
          readStrength(point + vec3(0, 0, reach.z)) - readStrength(point - vec3(0, 0, reach.z))) / reach;
        result = vec4(shadeSurface(point, normalize(slope + 1e-6 * ray), ray), 1.0);
        return;
      }
      if (after >= end) break;
      before = after;
    }
    discard;
  }

  // Each pixel starts at another depth, or the steps would show as rings.
  float offset = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
  vec3 color = vec3(0.0);
  float cover = 0.0;
  for (int index = 0; index < STEPS; index++) {
    float depth = start + size * (float(index) + offset);
    if (depth > end || cover > 0.99) break;
    vec2 found = readField(eye + ray * depth);
    float strength = abs(found.r);
    // level 0 is thin and 1 is thick.
    float part = 1.0 - exp(-size * exp(mix(0.0, 5.0, level)) * strength * strength);
    color += (1.0 - cover) * part * pickColor(found.r);
    cover += (1.0 - cover) * part;
  }
  if (cover < 0.002) discard;
  result = vec4(color / cover, cover);
}`;
