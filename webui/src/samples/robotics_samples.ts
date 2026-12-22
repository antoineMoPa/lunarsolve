// Robot arms. The first group builds an inverse kinematics solver from plain math, one idea per sample.
// The second group uses the functions of the library (lib/robotics.lisp) that do the same.
// A blank line starts a new cell, and a cell of comments shows as text.

import type { Sample } from "./sample_list.ts";

const SOLVER_GROUP = "Robotics: build an IK solver";

// Lessons 1 to 5: two links of length 2 and 1, in the plane.
const PLANE_ARM = `unknown q1, q2
elbow(q1) = [2*cos(q1), 2*sin(q1)]
hand(q1, q2) = elbow(q1) + [cos(q1 + q2), sin(q1 + q2)]`;

// The explicit derivatives can be called with symbolic or numeric joint angles.
const PLANE_JACOBIAN = `# Differentiate the hand coordinates to get these two columns.
J(q1, q2) = [[-2*sin(q1) - sin(q1 + q2), -sin(q1 + q2)], [2*cos(q1) + cos(q1 + q2), cos(q1 + q2)]]`;

const DRAW_PLANE_ARM = `# The arm as shapes, for draw
function build_arm(q)
  middle = approx(elbow(q[1]))
  tip = approx(hand(q[1], q[2]))
  return [segment([0, 0], middle), segment(middle, tip), middle, tip]
end`;

// Lessons 6 to 8: a waist that turns, then a shoulder and an elbow that bend.
const SPACE_FRAMES = `turn_z(q) = [[cos(q), -sin(q), 0, 0], [sin(q), cos(q), 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
turn_x(q) = [[1, 0, 0, 0], [0, cos(q), -sin(q), 0], [0, sin(q), cos(q), 0], [0, 0, 0, 1]]
shift(x, y, z) = [[1, 0, 0, x], [0, 1, 0, y], [0, 0, 1, z], [0, 0, 0, 1]]`;

const FIND_FRAMES = `function find_frames(q)
  waist = identity(4)
  shoulder = approx(waist*turn_z(q[1])*shift(0, 0, 1)*turn_x(pi/2))
  elbow = approx(shoulder*turn_z(q[2])*shift(2, 0, 0))
  hand = approx(elbow*turn_z(q[3])*shift(3/2, 0, 0))
  return [waist, shoulder, elbow, hand]
end`;

const READ_FRAMES = `read_axis(frame) = [frame[1][3], frame[2][3], frame[3][3]]
read_origin(frame) = [frame[1][4], frame[2][4], frame[3][4]]`;

const BUILD_SPACE_ARM = `# The arm as shapes, for draw
function build_arm(frames)
  p = [read_origin(frame) for frame in frames]
  return [segment(p[1], p[2]), segment(p[2], p[3]), segment(p[3], p[4]), p[2], p[3], p[4]]
end`;

const FIND_JACOBIAN = `function find_jacobian(frames)
  hand = read_origin(frames[4])
  columns = [cross(read_axis(frames[k]), hand - read_origin(frames[k])) for k in 1..3]
  return transpose(columns)
end`;

const SOLVER_LESSONS: Sample[] = [
  {
    group: SOLVER_GROUP, title: "1. Where is the hand?",
    source: String.raw`# ### Forward kinematics: from the angles to the hand
# The arm has two rigid bars, the links. A joint at the start of each link turns it. The first link has length 2 and makes the angle $q_1$ with the x axis. The second has length 1, and $q_2$ starts from the first link, so it points at $q_1 + q_2$. Add the two links.

${PLANE_ARM}
hand(q1, q2)

${DRAW_PLANE_ARM}

# Move the sliders. Two angles decide where the hand is.

a = slider(0.5, -3, 3, 0.1)
b = slider(1, -3, 3, 0.1)
approx(hand(a, b))

draw(build_arm([a, b]))`,
    summary: "The angles of the joints give the position of the hand: add one cosine and one sine per link. Inverse kinematics asks the opposite question: which angles put the hand on a target?",
  },
  {
    group: SOLVER_GROUP, title: "2. How each joint moves the hand",
    source: String.raw`# ### The Jacobian
# Turn one joint a little: where does the hand go? The derivative by $q_1$ answers for joint 1, the derivative by $q_2$ for joint 2. Each one is a column of the Jacobian $J$.

${PLANE_ARM}
jacobian(hand(q1, q2), [q1, q2])

${PLANE_JACOBIAN}

${DRAW_PLANE_ARM}

# Two more lines start at the hand: the columns of $J$. They show where each joint pushes the hand, and how fast. Each is at a right angle to the line from its joint to the hand.

a = slider(0.5, -3, 3, 0.1)
b = slider(1, -3, 3, 0.1)
now = approx(J(a, b))
tip = approx(hand(a, b))
by_joint_1 = segment(tip, tip + [now[1][1], now[2][1]])
by_joint_2 = segment(tip, tip + [now[1][2], now[2][2]])
draw(build_arm([a, b]), by_joint_1, by_joint_2)

# For a small turn $dq$, the hand moves by about $J\,dq$. Compare it with the real move.

turn = [0.02, -0.01]
approx(now*turn, 4)
approx(approx(hand(a + turn[1], b + turn[2])) - tip, 4)`,
    summary: "The Jacobian holds one column per joint: the direction and speed of the hand when only that joint turns. For a small turn dq, the hand moves by about J·dq.",
  },
  {
    group: SOLVER_GROUP, title: "3. One step towards the target",
    source: String.raw`# ### Turn the question around
# $J\,dq$ is the move of the hand. We want that move to be the miss, $target - hand$. So solve $J\,dq = miss$ for $dq$: a linear system.

${PLANE_ARM}
${PLANE_JACOBIAN}

q = [0.3, 1]
target = [1, 2]
miss = target - approx(hand(q[1], q[2]))
miss

dq = solve(approx(J(q[1], q[2])), miss)
approx(dq, 4)

${DRAW_PLANE_ARM}

# The hand lands closer, but not on the target: $J$ is only right for small moves, and the hand moves on curves.

miss_after = target - approx(hand(q[1] + dq[1], q[2] + dq[2]))
approx([norm(miss), norm(miss_after)], 4)

draw(build_arm(q), build_arm(q + dq), target)`,
    summary: "The hand should move by miss = target − hand, and a small turn dq moves it by J·dq. So one step solves the linear system J·dq = miss. The hand lands closer, not exactly on the target.",
  },
  {
    group: SOLVER_GROUP, title: "4. Repeat until the hand arrives",
    source: String.raw`# ### The solver
# Measure the miss, solve $J\,dq = miss$, turn the joints, and start again. This is Newton's method.

${PLANE_ARM}
${PLANE_JACOBIAN}

function find_poses(target, start)
  q = start
  poses = [q]
  for k in 1..10
    miss = target - approx(hand(q[1], q[2]))
    if norm(miss) < 1e-6
      return poses
    end
    q = approx(q + solve(approx(J(q[1], q[2])), miss))
    poses = append(poses, q)
  end
  return poses
end

# One row per step.

poses = find_poses([1, 2], [0.3, 1])
poses

# The distance left after each step. Near the end, the number of correct digits about doubles every time.

[approx(norm([1, 2] - approx(hand(q[1], q[2]))), 3) for q in poses]

${DRAW_PLANE_ARM}

# Every pose, from the start to the target.

draw([build_arm(q) for q in poses], [1, 2])`,
    summary: "Repeat the step of the last lesson until the miss is tiny: that is Newton's method, and a whole inverse kinematics solver. Near the target, each step about doubles the number of correct digits.",
  },
  {
    group: SOLVER_GROUP, title: "5. When the arm is straight",
    source: String.raw`# ### Where the solver breaks
# Straight arm, $q_2 = 0$: both joints push the hand in the same direction, and no turn moves it along the arm. The determinant of $J$ is 0 there, for any $q_1$.

${PLANE_ARM}
${PLANE_JACOBIAN}
simplify(det(J(q1, 0)))

# Bend the elbow by only 0.01 and take one step.

straight = [0.5, 0.01]
approx(solve(approx(J(straight[1], straight[2])), [1, 2] - approx(hand(straight[1], straight[2]))), 4)

# The step turns the elbow by 174 radians, almost 28 full turns. The fix is to make big turns expensive. Choose the $dq$ that makes this smallest:
# $$|J\,dq - miss|^2 + \lambda^2 |dq|^2$$
# The number $\lambda$, damping in the code, is the price of a turn. The answer is $dq = J^T (J J^T + \lambda^2 I)^{-1}\, miss$, with $J^T$ the transpose of $J$ and $I$ the identity matrix. When $\lambda > 0$, the inverse always exists. This is damped least squares.

function find_step(J, miss, damping)
  return approx(transpose(J)*solve(J*transpose(J) + damping^2*identity(2), miss))
end
find_step(approx(J(straight[1], straight[2])), [1, 2] - approx(hand(straight[1], straight[2])), 0.5)

${DRAW_PLANE_ARM}

# Drag the target, also out of reach (further than 3). The arm stretches towards it and stays calm.

target = [2.5, 2.5]
q = straight
for k in 1..30
  q = approx(q + find_step(approx(J(q[1], q[2])), target - approx(hand(q[1], q[2])), 0.5))
end
q

draw(build_arm(q), target)`,
    summary: "When the arm is straight, the Jacobian loses a direction and a Newton step explodes. Damped least squares also charges for the size of the turn, so the steps stay small, even with a target out of reach.",
  },
  {
    group: SOLVER_GROUP, title: "6. In 3D: one frame per joint",
    source: String.raw`# ### Frames
# In 3D, a $4 \times 4$ matrix holds the place of a joint: three columns for its axes $x$, $y$, $z$, and a last column for its origin. This is the frame of the joint. Its last row is always 0, 0, 0, 1.
# Turning and shifting are matrices too. Read a product from left to right: each matrix moves the frame along or around its own axes.

${SPACE_FRAMES}
unknown q
turn_z(q)*shift(2, 0, 0)

# Walk along the arm, from joint to joint. Every joint turns around the z axis of its own frame. The waist needs a vertical axis, the shoulder and the elbow a horizontal one: turn_x(pi/2) tips the axis over after the waist.

${FIND_FRAMES}
frames = find_frames([0.5, 0.8, -1])
approx(frames[4], 4)

# The last column of each frame gives the points to draw.

${READ_FRAMES}
${BUILD_SPACE_ARM}

a = slider(0.5, -3, 3, 0.1)
b = slider(0.8, -3, 3, 0.1)
c = slider(-1, -3, 3, 0.1)
draw(build_arm(find_frames([a, b, c])))`,
    summary: "A 4×4 matrix holds the place and the axes of a joint. Multiply one turn and one shift per link to walk from the base to the hand: that is forward kinematics in 3D.",
  },
  {
    group: SOLVER_GROUP, title: "7. In 3D: the Jacobian without derivatives",
    source: String.raw`# ### A cross product per joint
# A joint turns everything after it around its axis $z$. A point at $r$ from the joint then moves at $z \times r$. So the column of joint $k$ is
# $$J_k = z_k \times (hand - origin_k)$$

${SPACE_FRAMES}
${FIND_FRAMES}
${READ_FRAMES}

${FIND_JACOBIAN}
q = [0.5, 0.8, -1]
approx(find_jacobian(find_frames(q)), 5)

# Check it: turn each joint by 0.0001, measure the move of the hand, and divide by 0.0001. The columns agree to about 3 decimals, because the turn is small but not zero.

function measure_column(q, k)
  small = 1e-4
  turned = q + small*identity(3)[k]
  return (read_origin(find_frames(turned)[4]) - read_origin(find_frames(q)[4]))/small
end
approx(transpose([measure_column(q, k) for k in 1..3]), 5)`,
    summary: "A joint moves the hand at a right angle to its axis and to the line that joins them: a cross product. So the frames alone give the Jacobian, with no derivative to compute.",
  },
  {
    group: SOLVER_GROUP, title: "8. The full solver in 3D",
    source: String.raw`# ### All the parts together
# Frames (lesson 6), Jacobian (lesson 7), and damped steps (lesson 5), repeated (lesson 4).

${SPACE_FRAMES}
${READ_FRAMES}
${FIND_FRAMES}

${FIND_JACOBIAN}

function find_angles(target, start)
  q = start
  for k in 1..30
    frames = find_frames(q)
    miss = target - read_origin(frames[4])
    if norm(miss) < 1e-8
      return q
    end
    J = find_jacobian(frames)
    q = approx(q + transpose(J)*solve(J*transpose(J) + 0.1^2*identity(3), miss))
  end
  return q
end

${BUILD_SPACE_ARM}

# Drag the target: the arm follows.

target = [1.5, 1, 2]
q = find_angles(target, [0.5, 0.5, 0.5])
q

draw(build_arm(find_frames(q)), target)

# The library does the same work in one line. Compare the angles for the first target. From another start, an arm can reach the same target with other angles. dh takes the turn around z, the shift along z, the shift along x, and the turn around x.

unknown q1, q2, q3
inverse_kinematics(dh(q1, 1, 0, pi/2)*dh(q2, 0, 2, 0)*dh(q3, 0, 3/2, 0), [q1, q2, q3], [1.5, 1, 2])`,
    summary: "Frames, a Jacobian from cross products, and damped steps in a loop: a complete inverse kinematics solver, in plain math. inverse_kinematics from the library does the same work in one line.",
  },
];

const LIBRARY_SAMPLES: Sample[] = [
  {
    group: "Robotics", title: "Forward kinematics",
    source: `# Each link is a Denavit-Hartenberg transform dh(theta, d, a, alpha)
unknown q1, q2
T = dh(q1, 0, 2, 0)*dh(q2, 0, 1, 0)
T

# The last column of T is the position. Its Jacobian tells how the joints move it
jacobian([T[1][4], T[2][4]], [q1, q2])`,
    summary: "dh gives the 4x4 transform of one link. The product T1*T2 places the end effector: its last column is the position. The Jacobian of that position tells how the joints move it.",
  },
  {
    group: "Robotics", title: "Inverse kinematics in 3D",
    source: `# A waist, a shoulder and an elbow
unknown q1, q2, q3
links = [dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0), dh(q3, 0, 3/2, 0)]
T = links[1]*links[2]*links[3]

# Drag the target: the arm follows. The last row of ik_steps is the closest pose, even out of reach
target = [1.5, 1, 2]
steps = ik_steps(T, [q1, q2, q3], target)
q = steps[size(steps)[1]]
q

draw(arm(links, [q1, q2, q3], q), target)`,
    summary: "ik_steps moves the joints by pinv(J)·(target − position) until the end effector reaches the target. arm turns the joint values into points and segments for draw.",
  },
  {
    group: "Robotics", title: "Inverse kinematics, step by step",
    source: `unknown q1, q2, q3
links = [dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0), dh(q3, 0, 3/2, 0)]
T = links[1]*links[2]*links[3]

# One row per step
steps = ik_steps(T, [q1, q2, q3], [-1, 2, 1/2])
steps

# Every pose in one picture
draw(arm(links, [q1, q2, q3], steps), [-1, 2, 1/2])`,
    summary: "Each row of ik_steps is one Newton step with the pseudo-inverse of the Jacobian. Drawn together, the poses show the arm closing in on the target.",
  },
  {
    group: "Robotics", title: "SCARA arm",
    source: `# Two revolute joints with vertical axes, then a vertical slide d3
unknown q1, q2, d3
links = [dh(q1, 1, 3/2, 0), dh(q2, 0, 6/5, pi), dh(0, d3, 0, 0)]
T = links[1]*links[2]*links[3]

# Two angles and a length
q = inverse_kinematics(T, [q1, q2, d3], [1, 2, 1/2])
q

draw(arm(links, [q1, q2, d3], q), [1, 2, 1/2])`,
    summary: "A SCARA arm turns in the horizontal plane and slides down to pick parts. d3 is a prismatic joint: an unknown offset d instead of an angle.",
  },
];

export const ROBOTICS_SAMPLES: Sample[] = [...SOLVER_LESSONS, ...LIBRARY_SAMPLES];
