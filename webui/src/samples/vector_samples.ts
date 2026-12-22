// Samples of vectors, 4x4 transforms, and a stereo picture made with them.

import type { Sample } from "./sample_list.ts";

export const VECTOR_SAMPLES: Sample[] = [
  {
    group: "Vectors", title: "Components and products",
    source: "v = vec3(1, 2, 3)\nv.x + v.z\n\n# The first two items, two ways\n[v.xy, v[1..2]]\n\n# The dot product\nv*vec3(4, 5, 6)\n\n# Item by item\nv .* vec3(4, 5, 6)\n\nnormalize([3, 4])",
    summary: "vec3 makes a vector. v.x reads one item, v.xy and v[1..2] several. The * of two vectors is the dot product, .* multiplies item by item, and normalize gives the vector of length 1.",
  },
  {
    group: "Vectors", title: "Transform matrix",
    source: "# Double the size, turn a quarter about z, then move\nm = transform_matrix([1, 2, 3], [0, 0, pi/2], 2)\n\ntransform_point(m, [1, 0, 0])\n\n# The inverse brings the point back\ntransform_point(inverse(m), [1, 4, 3])",
    summary: "transform_matrix puts a position, a rotation and a scale in one 4x4 matrix. transform_point applies it to a point, and the inverse matrix undoes it.",
  },
  {
    group: "Vectors", title: "Velocity on a helix",
    source: "unknown t\nposition = [cos(t), sin(t), t/2]\n\n# The derivative of a position is a velocity\nvelocity = derive(position, t)\nvelocity\n\n# The speed never changes\nsimplify(norm(velocity))",
    summary: "derive works on each item of a vector. The derivative of a position is the velocity, and its length is the speed.",
  },
  {
    group: "Vectors", title: "3D Point Constellation",
    source: `# Cross your eyes until the two pictures become one: the stars then float in 3D
unknown x, y, t
height(k) = (2k - 19)/18
width(k) = sqrt(1 - height(k)^2)
ball = [[width(k)*cos(2.4k), height(k), width(k)*sin(2.4k)] for k in 1..18]
# Some stars are nearer to the center than others
stars = [approx((0.75 + 0.25sin(5k))*ball[k], 3) for k in 1..18]

# Turn the stars about the vertical axis
turned = [transform_point(rotation_y(t), star) for star in stars]

# Where an eye beside the center sees a point, from a distance of 4
look(p, eye) = [2(p.x - eye)/(4 - p.z), 2p.y/(4 - p.z)]
glow(spot, middle) = exp(-3000((x - middle - spot.x)^2 + (y - spot.y)^2))

# Crossed eyes: the view of the left eye goes to the right
left_eye = sum([glow(look(p, -0.15), 0.65) for p in turned])
right_eye = sum([glow(look(p, 0.15), -0.65) for p in turned])
heatmap(left_eye + right_eye, x, -1.3, 1.3, y, -0.7, 0.7)`,
    summary: "Two eyes see the same turning stars from two places. Each view is a sum of small glows. Cross your eyes until the two pictures become one, and the stars float in 3D.",
  },
];
