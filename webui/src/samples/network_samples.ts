// Builds a trainer for a small neural network from plain math, one idea per sample. It works like train_network
// (lib/activations.lisp): one layer of tanh neurons, and the damped step of the robotics lessons.
// A blank line starts a new cell, and a cell of comments shows as text.

import type { Sample } from "./sample_list.ts";

const TRAINER_GROUP = "Neural networks: build a trainer";

// Four neurons: w holds 4 input weights, 4 shifts, 4 output weights, then the shift of the output.
const NETWORK = `unknown x, y
answer(w, x) = sum([w[8 + j]*tanh(w[j]*x + w[4 + j]) for j in 1..4]) + w[13]
start = [1, -1, 0.5, 1.5, 0.5, 1, -0.5, -1, 0.1, 0.1, 0.1, 0.1, 0.1]`;

const EXAMPLES = `inputs = [k/2 for k in -6..6]
wanted = [approx(sin(t)) for t in inputs]
find_misses(w) = [approx(answer(w, inputs[k])) - wanted[k] for k in 1..13]
measure_error(misses) = approx(dot(misses, misses)/13)`;

const FIND_SLOPES = `function find_slopes(w, x)
  h = [approx(tanh(w[j]*x + w[4 + j])) for j in 1..4]
  s = [w[8 + j]*(1 - h[j]^2) for j in 1..4]
  return approx([x*s[1], x*s[2], x*s[3], x*s[4], s[1], s[2], s[3], s[4], h[1], h[2], h[3], h[4], 1])
end`;

const DRAW_FIT = "draw(y == answer(w, x), [[inputs[k], wanted[k]] for k in 1..13])";

export const NETWORK_SAMPLES: Sample[] = [
  {
    group: TRAINER_GROUP, title: "1. A network is a formula",
    source: String.raw`# ### One neuron
# A neuron multiplies its input by a weight, adds a shift, and bends the result with tanh. Move the sliders: $a$ makes the step steeper, $b$ moves it, $c$ makes it taller.

unknown x, y
a = slider(2, -4, 4, 0.1)
b = slider(1, -4, 4, 0.1)
c = slider(1, -2, 2, 0.1)
plot(c*tanh(a*x + b), x, -4, 4)

# ### Four neurons
# The network adds four of these steps, and one last shift. That makes 13 numbers, the weights, in one list $w$.

${NETWORK}
answer(start, x)

# Training looks for the $w$ that gives this curve the shape we want.

plot(answer(start, x), sin(x), x, -3, 3)`,
    summary: "A neuron is a smooth step: c·tanh(a·x + b). A network with one layer adds several steps. Its weights are plain numbers, and training looks for good ones.",
  },
  {
    group: TRAINER_GROUP, title: "2. Measure how wrong it is",
    source: String.raw`# ### Examples
# We want the network to imitate $\sin(x)$. Take 13 inputs, and the answer we want for each.

${NETWORK}
inputs = [k/2 for k in -6..6]
wanted = [approx(sin(t)) for t in inputs]
[[inputs[k], wanted[k]] for k in 1..13]

# A miss is the answer of the network minus the answer we want.

find_misses(w) = [approx(answer(w, inputs[k])) - wanted[k] for k in 1..13]
approx(find_misses(start), 3)

# The error is the mean of the squared misses: one number, 0 when the network is perfect.

measure_error(misses) = approx(dot(misses, misses)/13)
measure_error(find_misses(start))

# The points are the examples, the curve is the network before training.

w = start
${DRAW_FIT}`,
    summary: "Examples say which answer we want for some inputs. The error is the mean of the squared misses. Training makes this one number as small as possible.",
  },
  {
    group: TRAINER_GROUP, title: "3. The slope of each weight",
    source: String.raw`# ### Which way to turn each weight?
# Change one weight a little: how much does the answer change? The derivative says it. For one neuron:

unknown a, b, c, d, x, y
gradient(c*tanh(a*x + b) + d, [a, b, c, d])

# With $h = \tanh(ax + b)$, these are $x\,s$, $s$, $h$ and $1$, where $s = c\,(1 - h^2)$. One $h$ per neuron gives all its slopes: this reuse is backpropagation.

${NETWORK}
${FIND_SLOPES}
approx(find_slopes(start, 2), 3)

# Check it: change each weight by 0.0001, measure the change of the answer, and divide by 0.0001.

measure_slope(w, x, k) = (answer(w + 1e-4*identity(13)[k], x) - answer(w, x))/1e-4
[approx(measure_slope(start, 2, k), 3) for k in 1..13]`,
    summary: "The slope of a weight says how much the answer changes when that weight changes. The chain rule gives all of them from the activity of each neuron: that is backpropagation.",
  },
  {
    group: TRAINER_GROUP, title: "4. Walk downhill",
    source: String.raw`# ### Gradient descent
# Put the slopes of every example in a matrix $J$: one row per example, one column per weight. The slope of the error is then $\frac{2}{13} J^T misses$. Step against it, and repeat.

${NETWORK}
${EXAMPLES}

${FIND_SLOPES}

function walk_downhill(w, count, rate)
  errors = [measure_error(find_misses(w))]
  for k in 1..count
    misses = find_misses(w)
    J = [find_slopes(w, t) for t in inputs]
    w = approx(w - rate*2/13*transpose(J)*misses)
    errors = append(errors, measure_error(find_misses(w)))
  end
  return [w, errors]
end

# 60 steps. The error falls fast, then slowly.

result = walk_downhill(start, 60, 0.1)
w = result[1]
errors = result[2]
approx([errors[1], errors[11], errors[31], errors[61]], 3)

plot_points([[k - 1, errors[k]] for k in 1..61], "error")

${DRAW_FIT}`,
    summary: "Gradient descent moves every weight against the slope of the error, a little at a time. It is simple and it works, but it needs many steps. Large networks learn with variants of it.",
  },
  {
    group: TRAINER_GROUP, title: "5. A better step: the one of the robot arm",
    source: String.raw`# ### Solve for the step
# A small change $dw$ of the weights changes the answers by about $J\,dw$. We want that change to cancel the misses. A robot arm asks the same question: $J\,dq = miss$, with angles in place of weights.
# Damping keeps the step small, because $J$ is only right near $w$. Choose the $dw$ that makes this smallest:
# $$|J\,dw + misses|^2 + \lambda\,|dw|^2$$
# The answer solves $(J^T J + \lambda I)\,dw = -J^T misses$.

${NETWORK}
${EXAMPLES}

${FIND_SLOPES}

function find_step(w, damping)
  J = [find_slopes(w, t) for t in inputs]
  return approx(solve(approx(transpose(J)*J) + damping*identity(13), approx(-1*transpose(J)*find_misses(w))))
end

# One step from the start, with less and less damping: [damping, error after the step]. The error was 0.331. A little damping is best, and too little makes the step too long.

[[damping, approx(measure_error(find_misses(start + find_step(start, damping))), 3)] for damping in [100, 10, 1, 0.1, 0.01, 0.001]]`,
    summary: "Each step solves a linear system instead of following the slope: damped least squares, as for a robot arm that reaches for a target. The damping decides how far the step goes.",
  },
  {
    group: TRAINER_GROUP, title: "6. The full trainer",
    source: String.raw`# ### Let the damping adapt
# Did the step shrink the error? Keep it, and damp less. Did it not? Forget it, and damp more. This is the Levenberg-Marquardt method.

${NETWORK}
${EXAMPLES}

${FIND_SLOPES}

function train(w, count)
  damping = 1
  misses = find_misses(w)
  errors = [measure_error(misses)]
  for k in 1..count
    J = [find_slopes(w, t) for t in inputs]
    step_back = solve(approx(transpose(J)*J) + damping*identity(13), approx(transpose(J)*misses))
    next = approx(w - step_back)
    next_misses = find_misses(next)
    if measure_error(next_misses) < measure_error(misses)
      w = next
      misses = next_misses
      damping = damping/4
    else
      damping = damping*4
    end
    errors = append(errors, measure_error(misses))
  end
  return [w, errors]
end

# 25 steps. The error, every 5 steps:

result = train(start, 25)
w = result[1]
errors = result[2]
[approx(errors[1 + 5k], 3) for k in 0..5]

${DRAW_FIT}

# The library uses the same method, with 500 random examples. Both networks follow the sine between -3 and 3, and both go wrong outside: no example told them what to do there.

network = train_network(sin(x), [x], [[-3, 3]], 4)
plot(answer(w, x), network, sin(x), x, -6, 6)

# The mean and the largest distance to the sine, for ours then for the library.

network_error(answer(w, x), sin(x), [x], [[-3, 3]])
network_error(network, sin(x), [x], [[-3, 3]])`,
    summary: "Slopes, damped steps, and a damping that adapts: a complete trainer in plain math. 25 steps are enough for a sine. train_network does the same work in one line.",
  },
];
