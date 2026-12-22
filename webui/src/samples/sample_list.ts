// Every sample runs alone: it declares its own unknowns and functions.

import { CALCULUS_SAMPLES, FINANCE_SAMPLES, HEATMAP_SAMPLES, STRUCTURE_SAMPLES } from "./math_samples.ts";
import { DATA_SAMPLES } from "./data_samples.ts";
import { NETWORK_SAMPLES } from "./network_samples.ts";
import { ROBOTICS_SAMPLES } from "./robotics_samples.ts";
import { VECTOR_SAMPLES } from "./vector_samples.ts";

export interface Sample {
  group: string;
  title: string;
  /** An empty line starts a new cell. A cell of comments shows as text. */
  source: string;
  /** One or two sentences that explain the idea of the sample. The docs site shows them above the code. */
  summary?: string;
}

const RING_IMAGE = `function draw_ring(n)
  rows = []
  for i in 1..n
    row = []
    for j in 1..n
      d = (i - n/2)^2 + (j - n/2)^2
      if d > (n/4)^2 and d < (n/3)^2
        row = append(row, 255)
      else
        row = append(row, 0)
      end
    end
    rows = append(rows, row)
  end
  return rows
end

ring = draw_ring(48)`;

const SQUARE_WAVE = `function make_square_wave(count, half_period)
  wave = []
  for k in 0..count - 1
    if mod(floor(k/half_period), 2) == 0
      wave = append(wave, 1/2)
    else
      wave = append(wave, -1/2)
    end
  end
  return wave
end`;

export const SAMPLES: Sample[] = [
  {
    group: "Basics", title: "Text with formulas",
    source: `# # The area of a disk
# Cut it in rings of radius $r$ and width $dr$, then **add** their areas:
# $$A = \\int_0^R 2\\pi r\\,dr = \\pi R^2$$
# - click this text to edit it
# - the *Text* button starts a new one`,
    summary: "A text cell holds Markdown and LaTeX formulas between $ signs. This one derives the area of a disk, πR², from thin rings.",
  },
  { group: "Basics", title: "Exact fractions", source: "1/3 + 1/6", summary: "Lunarsolve keeps fractions exact: 1/3 + 1/6 gives 1/2, not 0.5." },
  { group: "Basics", title: "Square root", source: "sqrt(8)", summary: "sqrt simplifies a root instead of rounding it: sqrt(8) gives 2√2." },
  { group: "Basics", title: "Expand a power", source: "unknown x\nexpand((x + 1)^3)", summary: "unknown x declares x as a symbol. expand multiplies out (x + 1)³ into x³ + 3x² + 3x + 1." },
  { group: "Basics", title: "Your own function", source: "f(n) = n^2 + 1\nf(5)", summary: "f(n) = n^2 + 1 defines a function in one line. f(5) then gives 26." },
  {
    group: "Basics", title: "Loop and condition",
    source: `function sum_even(n)
  total = 0
  for k in 1..n
    if floor(k/2) == k/2
      total = total + k
    end
  end
  return total
end

# 2 + 4 + 6 + 8 + 10
sum_even(10)`,
    summary: "A function with a for loop and an if adds the even numbers from 1 to n. sum_even(10) gives 2 + 4 + 6 + 8 + 10 = 30.",
  },

  { group: "Algebra", title: "Solve an equation", source: "unknown x\nsolve(x^2 - 5x + 6 == 0)", summary: "solve finds the roots of x² − 5x + 6 = 0: x = 2 and x = 3." },
  { group: "Algebra", title: "Solve a formula you named", source: "unknown x\ny = x**3 + 2\nsolve(y == 29)", summary: "A name like y holds a formula. solve(y == 29) puts the formula of y in the equation, so x³ + 2 = 29." },
  { group: "Algebra", title: "Solve for x in a formula", source: "unknown x, y\nsolve(y == x**3 + 2, x)", summary: "With two unknowns, the second argument of solve says which one to isolate. solve writes x in terms of y." },
  { group: "Algebra", title: "Quadratic formula", source: "unknown x, a, b, c\nsolve(a*x^2 + b*x + c == 0, x)", summary: "solve works with letters as coefficients. The answer is the quadratic formula, with the square root of b² − 4ac." },
  { group: "Algebra", title: "Fractions, exp and sqrt", source: "unknown x\nsolve(1/x + 1/(x + 1) == 1)\n\n# e^x is 1 or 2\nsolve(exp(2x) - 3exp(x) + 2 == 0)\n\n# sqrt(x) is 1 or 2\nsolve(x - 3sqrt(x) + 2 == 0)", summary: "solve clears the fractions, and substitutes for exp(x) and √x. The three equations become quadratics: x² − x − 1 = 0, then e^x = 1 or 2, then √x = 1 or 2." },
  { group: "Algebra", title: "System of equations", source: "unknown x, y\nsolve([x + y == 3, x^2 + y^2 == 5])", summary: "solve takes a list of equations. The line x + y = 3 meets the circle x² + y² = 5 at (1, 2) and (2, 1)." },
  {
    group: "Algebra", title: "Current with a switch open or closed",
    source: `# A 12 V supply, a 6 ohm resistor, and an ideal switch in series.
# current is in amperes; voltage is the drop across the switch in volts.
# Open switch: current = 0. Closed switch: voltage = 0.
unknown current, voltage
solve([current*voltage == 0, 6*current + voltage == 12], [current, voltage])

# Open: no current and all 12 V across the switch.
# Closed: 2 A and no voltage across the switch.
# Both obey the circuit equation, 6*current + voltage = 12.
[6*0 + 12, 6*2 + 0]`,
    summary: "An ideal switch can be open or closed. Solve both states at once: (0 A, 12 V) and (2 A, 0 V). The product current*voltage = 0 keeps both possibilities; dividing by voltage would wrongly discard the closed switch.",
  },
  { group: "Algebra", title: "Numeric roots", source: "unknown x\nsolve(x^5 - x - 1 == 0)", summary: "No formula with roots solves x⁵ − x − 1 = 0, so solve gives the roots as decimals." },

  {
    group: "Geometry", title: "Circumcircle and Euler line",
    source: `a = [0, 0]; b = [4, 0]; c = [1, 3]

# Three centers of the triangle
o = circumcenter(a, b, c)
g = centroid(a, b, c)
h = orthocenter(a, b, c)

# Drag a, b or c: one line always holds the three centers
draw(polygon(a, b, c), circle(a, b, c), line(o, h), a, b, c, o, g, h)`,
    summary: "circumcenter, centroid and orthocenter build three centers of the triangle. The three centers lie on one line, the Euler line. Drag a corner: the centers stay on that line.",
  },
  {
    group: "Geometry", title: "Prove the Euler line",
    source: `unknown a, b, c, d, e, f
p = [a, b]; q = [c, d]; r = [e, f]

# The three centers are on one line, in every triangle
prove(collinear(circumcenter(p, q, r), centroid(p, q, r), orthocenter(p, q, r)))`,
    summary: "With letters for the corners, prove checks the claim for every triangle: the circumcenter, the centroid and the orthocenter are collinear.",
  },
  {
    group: "Geometry", title: "Parabola as a locus",
    source: `# q is as far from f as from the line. p moves along the line
unknown u, x, y
f = [0, 1]; p = [u, -1]
directrix = line([0, -1], [1, -1])
q = intersect(perpendicular_bisector(f, p), perpendicular(directrix, p))

# The path of q when p moves
curve = locus(q, u)
curve

draw(curve, directrix, f)`,
    summary: "q stays as far from the focus f as from the line. locus traces q while p moves along the line, and the curve that q draws is a parabola.",
  },
  {
    group: "Geometry", title: "Points and segments in space",
    source: `# Points with 3 coordinates draw in 3D. Drag a corner to move it, or the box to turn it
a = [0, 0, 0]; b = [2, 0, 0]; c = [1, sqrt(3), 0]
d = [1, sqrt(3)/3, 2*sqrt(6)/3]
draw([segment(a, b), segment(b, c), segment(c, a), segment(a, d), segment(b, d), segment(c, d)], a, b, c, d)`,
    summary: "A point [x, y, z] has 3 coordinates, so draw shows it in a box that turns. Here the six edges of a regular tetrahedron.",
  },
  {
    group: "Geometry", title: "Voronoi cells and convex hull",
    source: `points = [[-2, 1], [0, 2], [2, 2.4], [3, 0], [1, -1], [-1, -0.6], [0.8, 0.7]]
draw(voronoi(points), convex_hull(points), points)`,
    summary: "voronoi splits the plane into the cells closest to each point. convex_hull wraps the points in the smallest convex polygon.",
  },
  {
    group: "Geometry", title: "Tangents from a point to a circle",
    source: `# Drag p, or the center c
c = [0, 0]; p = [5, 0]
k = circle(c, 3)
draw(k, tangents(p, k), p, c)`,
    summary: "tangents draws the two lines from p that touch the circle k. Drag p closer: when p enters the circle, the tangents disappear.",
  },

  { group: "Calculus", title: "Derivative", source: "unknown x\nderive(sin(x)/x)", summary: "derive applies the quotient rule to sin(x)/x, and gives cos(x)/x − sin(x)/x²." },
  { group: "Calculus", title: "Integral", source: "unknown x\nintegrate(x*exp(x))", summary: "integrate finds an antiderivative of x·e^x by parts: (x − 1)·e^x." },
  { group: "Calculus", title: "Partial derivative", source: "unknown x, y\nderive(x^2*y, y)", summary: "The second argument of derive names the variable. Against y, x²y gives x²: x stays a constant." },
  { group: "Calculus", title: "Jacobian", source: "unknown r, a\nJ = jacobian([r*cos(a), r*sin(a)], [r, a])\nJ\n\n# The determinant is the r of r dr da\nsimplify(det(J))", summary: "jacobian gives one row per formula and one column per unknown. For polar coordinates, its determinant is r: the area factor of r dr da." },
  ...CALCULUS_SAMPLES,

  ...STRUCTURE_SAMPLES,
  ...DATA_SAMPLES,
  ...FINANCE_SAMPLES,

  { group: "Plots", title: "Two curves", source: "unknown x\nplot(sin(x), x/3)", summary: "plot draws several formulas of x on the same axes, here sin(x) and x/3. The curves cross where sin(x) = x/3." },
  { group: "Plots", title: "Circle", source: "unknown x, y\nplot(x^2 + y^2 == 4)", summary: "An equation in x and y draws the curve where the equation holds: x² + y² = 4 is the circle of radius 2." },
  { group: "Plots", title: "Surface", source: "unknown x, y\nplot(x*y^2)", summary: "A formula of two unknowns draws a surface: the height above each point (x, y) is x·y²." },
  { group: "Plots", title: "Sphere", source: "unknown x, y, z\nplot(x^2 + y^2 + z^2 == 4)", summary: "An equation in x, y and z draws a surface in space: x² + y² + z² = 4 is the sphere of radius 2." },
  ...HEATMAP_SAMPLES,

  { group: "Animated (t)", title: "Moving wave", source: "unknown x, t\nplot(sin(2x + t), sin(x - t)/2, -5, 5)", summary: "An unknown named t makes the plot an animation. sin(2x + t) moves left and sin(x − t)/2 moves right." },
  { group: "Animated (t)", title: "Breathing circle", source: "unknown x, y, t\nplot(x^2 + y^2 == 2 + sin(t), t, 0, 6.28)", summary: "The radius² of the circle is 2 + sin(t), so the circle grows and shrinks as t runs from 0 to 2π." },
  { group: "Animated (t)", title: "Rippling surface", source: "unknown x, y, t\nplot(sin(x + t)*cos(y), -3, 3)", summary: "The surface sin(x + t)·cos(y) moves as t grows: the waves travel along x." },
  { group: "Animated (t)", title: "Dancing Julia set", source: "unknown z, c, t\nfractal(z^2 + 0.7885*exp(i*t), 200)", summary: "The constant c = 0.7885·e^(it) turns around a circle as t grows, and the Julia set changes shape at each step." },

  { group: "Fractals (GPU)", title: "Mandelbrot set", source: "unknown z, c\nfractal(z^2 + c)", summary: "fractal repeats z → z² + c from z = 0 for each point c. The dark points never escape: together they form the Mandelbrot set. The GPU draws the picture, so zooming stays fast." },
  { group: "Fractals (GPU)", title: "Julia set", source: "unknown z, c\nfractal(z^2 + (-4/5 + 39/250*i), 300)", summary: "With a fixed c, fractal repeats z → z² + c from each starting point z. The colors show how fast z escapes, and the dark points never escape." },
  { group: "Fractals (GPU)", title: "Julia set, spirals", source: "unknown z, c\nfractal(z^2 + (-7/10 + 27/100*i), 300)", summary: "Another value of c, near the edge of the Mandelbrot set, gives a Julia set full of spirals." },
  { group: "Fractals (GPU)", title: "Julia dendrite", source: "unknown z, c\nfractal(z^2 + i, 200)", summary: "With c = i, the Julia set has no inside: the set is a tree of thin branches, a dendrite." },
  { group: "Fractals (GPU)", title: "Multibrot, power 3", source: "unknown z, c\nfractal(z^3 + c)", summary: "z³ + c in place of z² + c gives a Mandelbrot set with 2 lobes instead of 1." },
  { group: "Fractals (GPU)", title: "Multibrot, power 4", source: "unknown z, c\nfractal(z^4 + c)", summary: "With z⁴ + c, the set has a symmetry of order 3." },
  { group: "Fractals (GPU)", title: "Domain coloring: rational", source: "unknown z\nplot_complex((z^2 - 1)/(z^2 + z + 1), -3, 3)", summary: "plot_complex colors each point z by the value of the function: the hue gives the angle, the brightness the size. The colors turn around the zeros at ±1 and around the poles in the other direction." },
  { group: "Fractals (GPU)", title: "Domain coloring: sin", source: "unknown z\nplot_complex(sin(z), -4, 4)", summary: "On the complex plane, sin(z) has zeros at every multiple of π on the real line, and grows fast away from that line." },
  { group: "Fractals (GPU)", title: "Domain coloring: essential singularity", source: "unknown z\nplot_complex(exp(1/z), -1, 1)", summary: "e^(1/z) has an essential singularity at 0: near 0, the function takes nearly every value, so every color crowds around the center." },

  { group: "Complex numbers", title: "Product", source: "(1 + 2i)*(3 - i)", summary: "i is the imaginary unit, with i² = −1. (1 + 2i)(3 − i) gives 5 + 5i." },
  { group: "Complex numbers", title: "Inverse", source: "1/(1 + i)", summary: "1/(1 + i) gives (1 − i)/2: the division multiplies the top and bottom by the conjugate." },
  { group: "Complex numbers", title: "Root of -4", source: "sqrt(-4)", summary: "The square root of a negative number is imaginary: sqrt(−4) gives 2i." },
  { group: "Complex numbers", title: "Euler's identity", source: "exp(i*pi)", summary: "exp(i·π) gives exactly −1: Euler's identity, e^(iπ) + 1 = 0." },
  { group: "Complex numbers", title: "Parts of 3 + 4i", source: "[re(3 + 4i), im(3 + 4i), conj(3 + 4i), arg(3 + 4i)]", summary: "re and im give the real and imaginary parts, 3 and 4. conj flips the sign of the imaginary part, and arg gives the angle with the real axis." },
  { group: "Complex numbers", title: "Modulus", source: "abs(3 + 4i)", summary: "abs gives the distance of 3 + 4i from 0: √(3² + 4²) = 5." },

  { group: "Integers", title: "Greatest common divisor", source: "gcd(12, 18, 30)", summary: "gcd gives the largest number that divides 12, 18 and 30: 6." },
  { group: "Integers", title: "Factor 2^64 + 1", source: "factor(2^64 + 1)", summary: "factor splits a 20-digit number into primes: 2⁶⁴ + 1 = 274177 × 67280421310721." },
  { group: "Integers", title: "Mersenne prime test", source: "is_prime(2^61 - 1)", summary: "is_prime tests a 19-digit number without dividing by every smaller number. 2⁶¹ − 1 is prime." },
  { group: "Integers", title: "Primes up to 100", source: "primes(100)", summary: "primes(100) lists the 25 primes up to 100." },
  { group: "Integers", title: "Bézout coefficients", source: "bezout(240, 46)", summary: "bezout finds whole numbers a and b with 240a + 46b = gcd(240, 46) = 2." },
  { group: "Integers", title: "Modular power", source: "power_mod(4, 13, 497)", summary: "power_mod computes 4¹³ mod 497 without the full power: the answer is 445." },
  {
    group: "Integers", title: "RSA encryption",
    source: `# Two secret primes give a public key (n, e) and a private key d
p = next_prime(10^30)
q = next_prime(3*10^30)
n = p*q
e = 65537
d = inverse_mod(e, (p - 1)*(q - 1))

# Anyone can encrypt with n and e
cipher = power_mod("Hello RSA", e, n)
print(cipher)

# Only d decrypts
number_to_text(power_mod(cipher, d, n))`,
    summary: "RSA hides a message with a public key (n, e). Only d, built from the secret primes p and q, turns the cipher back into the text.",
  },
  { group: "Integers", title: "Factorial", source: "factorial(50)", summary: "factorial(50) gives all 65 digits of 50!, exactly." },
  { group: "Integers", title: "Fibonacci", source: "fibonacci(100)", summary: "fibonacci(100) gives the 100th Fibonacci number exactly: 354224848179261915075." },
  { group: "Integers", title: "Binomial", source: "binomial(10, 3)", summary: "binomial(10, 3) counts the ways to choose 3 items out of 10: 120." },

  { group: "Matrices", title: "Product", source: "m = [[1, 2], [3, 4]]\nm*m", summary: "A list of rows makes a matrix, and * multiplies matrices. m·m gives [[7, 10], [15, 22]]." },
  { group: "Matrices", title: "Determinant", source: "det([[1, 2], [3, 4]])", summary: "det gives the determinant: 1·4 − 2·3 = −2." },
  { group: "Matrices", title: "Inverse", source: "inverse([[1, 2], [3, 4]])", summary: "inverse gives the matrix that undoes this one, with exact fractions: [[−2, 1], [3/2, −1/2]]." },
  { group: "Matrices", title: "Solve a system", source: "solve([[1, 2], [3, 4]], [5, 6])", summary: "solve with a matrix and a vector solves the linear system x + 2y = 5, 3x + 4y = 6: x = −4, y = 9/2." },
  { group: "Matrices", title: "Gauss-Jordan reduction", source: "rref([[1, 2, 3], [4, 5, 6], [7, 8, 9]])", summary: "rref reduces the rows until each pivot is 1, alone in its column: [[1, 0, −1], [0, 1, 2], [0, 0, 0]]. The row of zeros shows that the rows depend on each other." },
  { group: "Matrices", title: "Least squares with pinv", source: "A = [[1, 0], [1, 1], [1, 2], [1, 3]]\nb = [1, 3, 4, 4]\n\n# The closest line: where it starts, and its slope\npinv(A)*b", summary: "No line passes through (0, 1), (1, 3), (2, 4) and (3, 4). pinv gives the pseudo-inverse, and pinv(A)·b the closest fit by least squares: y = 3/2 + x." },
  { group: "Matrices", title: "Symbolic determinant", source: "unknown a, b, c, d\ndet([[a, b], [c, d]])", summary: "With letters, det gives the formula itself: ad − bc." },
  { group: "Matrices", title: "Fibonacci by matrix power", source: "[[1, 1], [1, 0]]^10", summary: "The powers of [[1, 1], [1, 0]] hold the Fibonacci numbers. The 10th power is [[89, 55], [55, 34]]." },
  { group: "Matrices", title: "Cross product", source: "cross([1, 0, 0], [0, 1, 0])", summary: "cross gives the vector at right angles to both: x × y = z, so [1, 0, 0] × [0, 1, 0] = [0, 0, 1]." },

  ...VECTOR_SAMPLES,

  { group: "Signal processing", title: "FFT", source: "fft([1, 2, 3, 4])", summary: "fft splits a signal into frequencies, with exact values: [10, −2 + 2i, −2, −2 − 2i]. The first value is the sum of the signal." },
  { group: "Signal processing", title: "FFT and back", source: "ifft(fft([1, 2, 3, 4]))", summary: "ifft undoes fft, so the signal comes back exactly: [1, 2, 3, 4]." },
  { group: "Signal processing", title: "Convolution", source: "convolve([1, 2, 3], [1, 1])", summary: "convolve slides one list over the other and adds the products: [1, 2, 3] with [1, 1] gives [1, 3, 5, 3]." },
  { group: "Signal processing", title: "Moving average", source: "moving_average([1, 2, 3, 4], 2)", summary: "moving_average replaces each item with the average of the last n items, which smooths the signal." },
  { group: "Signal processing", title: "Recursive filter", source: "filter([1], [1, -1/2], [1, 0, 0, 0])", summary: "filter runs the recursion y[n] = x[n] + y[n − 1]/2. A single pulse in gives a decaying echo out: 1, 1/2, 1/4, 1/8." },
  { group: "Signal processing", title: "Image: a ring", source: `${RING_IMAGE}\nshow_image(ring)`, summary: "A list of rows of numbers from 0 to 255 makes a gray image. show_image draws the ring that the function builds." },
  { group: "Signal processing", title: "Image: blurred ring", source: `${RING_IMAGE}\nshow_image(convolve2d(ring, blur_kernel(5)))`, summary: "convolve2d slides a small kernel over the image. The blur kernel averages each pixel with its neighbors." },
  { group: "Signal processing", title: "Image: edges of a ring", source: `${RING_IMAGE}\nshow_image(convolve2d(ring, sobel_x))`, summary: "The Sobel kernel measures how fast the brightness changes from left to right, so only the edges of the ring light up." },
  { group: "Signal processing", title: "Sound: square wave", source: `${SQUARE_WAVE}\n\n# 4000 samples, 8000 per second: half a second\nplay_sound(make_square_wave(4000, 9), 8000)`, summary: "play_sound plays a list of values as audio at 8000 samples per second. A square wave sounds buzzy because of its many harmonics." },

  { group: "Neural networks", title: "Activation functions", source: "unknown x\nplot(gelu(x), relu(x), sigmoid(x), -4, 4)", summary: "Neural networks pass each value through an activation function. The plot compares gelu, relu and sigmoid." },
  { group: "Neural networks", title: "Derivative of sigmoid", source: "unknown x\nderive(sigmoid(x))", summary: "derive gives the exact derivative of the sigmoid, which training uses to adjust the weights." },
  { group: "Neural networks", title: "Softmax", source: "softmax([1, 2, 3])", summary: "softmax turns a list of scores into probabilities that add up to 1. The largest score gets the largest share." },
  ...ROBOTICS_SAMPLES,
  {
    group: "Neural networks", title: "A network that learns a robot arm",
    source: `# A real arm: a waist, a shoulder and an elbow
unknown q1, q2, q3
links = [dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0), dh(q3, 0, 3/2, 0)]
T = links[1]*links[2]*links[3]

# Training: 500 random poses, angles to hand position. Fewer neurons miss more
ranges = [[-1, 2], [0, 1.5], [-2, 0]]
neurons = slider(8, 4, 16, 1)
net = train_network(T, [q1, q2, q3], ranges, neurons)
network_error(net, T, [q1, q2, q3], ranges)

# Backwards. Drag the target: the network guesses the angles, the real arm shows where they lead
target = [1.5, 1, 2]
steps = ik_steps(net, [q1, q2, q3], target, [0.5, 0.7, -1])
q = steps[size(steps)[1]]
pose = arm(links, [q1, q2, q3], q)
hand = pose[length(pose)]
approx(norm(hand - target), 3)
draw(pose, segment(hand, target), hand, target)`,
    summary: "train_network learns where the hand goes from random poses, and gives back a formula, so ik_steps can run it backwards. The gap between hand and target is the error of the network. More neurons close it, and a target outside the training poses opens it.",
  },
  { group: "Neural networks", title: "A tiny layer", source: "W = [[1, -1], [2, 1/2]]\nrelu(W*[1, 2])", summary: "A layer multiplies the input by a weight matrix W, then applies relu. relu sets the negative values to 0." },
  ...NETWORK_SAMPLES,

  { group: "Decimals", title: "Square root of 2", source: "approx(sqrt(2))", summary: "approx turns an exact value into a decimal: √2 ≈ 1.41421." },
  { group: "Decimals", title: "Pi to 30 digits", source: "approx(pi, 30)", summary: "The second argument of approx sets the number of digits: here, 30 digits of π." },
  { group: "Decimals", title: "A complex exponential", source: "approx(exp(i*pi/3))", summary: "e^(iπ/3) lies on the unit circle at 60°: approx gives 0.5 + 0.866i." },
  { group: "Decimals", title: "Numbers inside a formula", source: "unknown x\napprox(sqrt(2)*x + sigmoid(1))", summary: "approx turns the numbers into decimals and keeps the unknown x as it is." },
  { group: "Decimals", title: "A spectrum", source: "approx(fft([1, 2, 3]))", summary: "approx works on lists too: the spectrum of [1, 2, 3] in decimals." },

  { group: "Bits and automata", title: "Whole-number division", source: "[7 // 2, -7 // 2, 7 // -2]", summary: "// divides and rounds down: 7 // 2 is 3, and −7 // 2 is −4. / keeps the exact fraction." },
  { group: "Bits and automata", title: "Exact bits", source: "[xor(12, 10), bitand(12, 10), bitor(12, 10), xor(2^80, 2^80 + 3)]", summary: "xor, bitand and bitor work on the bits of whole numbers: 12 and 10 give 6, 8 and 14. The numbers stay exact, even past 2⁸⁰." },
  { group: "Bits and automata", title: "Rule 30", source: "automaton(30)", summary: "automaton draws a row of cells, each row computed from the one above by a rule. Rule 30 makes a pattern that looks random." },
  { group: "Bits and automata", title: "Rule 90 (Sierpinski)", source: "automaton(90)", summary: "Rule 90 sets each cell to the xor of its two neighbors, and draws the Sierpinski triangle." },
  { group: "Bits and automata", title: "Rule 110", source: "automaton(110, 201, 100)", summary: "Rule 110 builds structures that move and collide. The rule can compute anything that a computer can." },
  { group: "Bits and automata", title: "Life: a glider", source: "life(\"glider\")", summary: "In Conway's Game of Life, a cell lives on with 2 or 3 neighbors, and a new cell appears with exactly 3. The glider moves one cell diagonally every 4 steps." },
  { group: "Bits and automata", title: "Life: random soup", source: "life(\"random\")", summary: "life(\"random\") starts from random cells. The soup settles into still blocks, blinkers and a few gliders." },
  { group: "Bits and automata", title: "Life: R-pentomino", source: "life([[0, 1, 1], [1, 1, 0], [0, 1, 0]])", summary: "The R-pentomino has only 5 cells, yet the pattern takes over 1000 steps to settle." },
  { group: "Bits and automata", title: "Life: HighLife (B36/S23)", source: "life(\"random\", \"B36/S23\")", summary: "The second argument changes the rule: B36/S23 also creates a cell with 6 neighbors. HighLife has a pattern that copies itself." },
  { group: "Bits and automata", title: "Life: Day and Night (B3678/S34678)", source: "life(\"random\", \"B3678/S34678\")", summary: "In Day and Night, live and dead cells follow the same rule with the roles swapped, so the patterns look alike in both colors." },

  // From github.com/antoineMoPa/xor-explorer. bitplot(formula, i, j, size) starts at the cell (i, j) of the bottom left corner, size cells high.
  { group: "Bit plots (GPU)", title: "Square-Tile-Fractal", source: "bitplot(xor(i, j) - i < 1)", summary: "bitplot colors each cell (i, j) white where the condition holds. xor(i, j) − i < 1 draws a fractal of square tiles." },
  { group: "Bit plots (GPU)", title: "Square-Tile-Fractal, with time", source: "bitplot(xor(i, j) - i < mod(t, 5000), 0, 0, 4096)", summary: "With t in the condition, the bit plot animates: the bound grows with t and fills more of the tiles. The extra arguments set the corner and the size of the view." },
  { group: "Bit plots (GPU)", title: "XOR rocket", source: "bitplot(xor(i, j) * i < 1 + mod(t, 10000), -500, 0, 640)", summary: "Another xor formula, with the bound growing with t, draws a shape that rises like a rocket." },
  { group: "Bit plots (GPU)", title: "Lines", source: "bitplot(xor(i, j) * mod(i, j) > t)", summary: "xor(i, j)·mod(i, j) > t draws lines that change as t grows." },
  { group: "Bit plots (GPU)", title: "Triangles", source: "bitplot(xor(i, j) // mod(i, j) < 1)", summary: "Dividing xor(i, j) by mod(i, j) gives a pattern of triangles." },
  { group: "Bit plots (GPU)", title: "Sierpinski", source: "bitplot(xor(i, j) // (i + j) < 1)", summary: "xor(i, j) // (i + j) < 1 holds where xor(i, j) is less than i + j, and draws Sierpinski triangles." },
  { group: "Bit plots (GPU)", title: "Multitexture, origin", source: "bitplot(mod(xor(i, j), j // i) < 1)", summary: "mod(xor(i, j), j // i) < 1 makes a different texture in each region of the plane. This view starts at the origin." },
  { group: "Bit plots (GPU)", title: "Multitexture, city", source: "bitplot(mod(xor(i, j), j // i) < 1, 2390, 34495, 640)", summary: "The same formula, far from the origin, looks like a city seen from above." },
  { group: "Bit plots (GPU)", title: "Multitexture, city 2", source: "bitplot(mod(xor(i, j), j // i) < 1, -4029, -20501, 160)", summary: "Another region of the same formula, zoomed in, with a different city." },
  { group: "Bit plots (GPU)", title: "Multitexture, stars", source: "bitplot(mod(xor(i, j), j // i) < 1, 97, 140506, 640)", summary: "Far up the j axis, the same formula draws scattered points like stars." },
  { group: "Bit plots (GPU)", title: "It's alive!", source: "bitplot(xor(i, j) == mod(i // j * t // 100, 1000), 0, -100, 320)", summary: "The cells where xor(i, j) equals a value that changes with t blink on and off, and the pattern seems to move." },
  { group: "Bit plots (GPU)", title: "Weird tree", source: "bitplot(xor(i, j) - i < bitor(j, bitand(i, j // 2)))", summary: "Mixing xor, bitor and bitand in one condition draws a branching shape like a tree." },

  { group: "Quantum", title: "A qubit in superposition", source: "H * ket(\"0\")", summary: "The Hadamard gate H turns |0⟩ into an equal mix of |0⟩ and |1⟩, with amplitudes 1/√2." },
  { group: "Quantum", title: "Measure a coin 1000 times", source: "measure(ket(\"+\"), 1000)", summary: "measure reads the state |+⟩ 1000 times. Each reading gives 0 or 1, about half the time each." },
  { group: "Quantum", title: "Bloch sphere of |+>", source: "bloch(ket(\"+\"))", summary: "bloch draws a qubit as an arrow on a sphere: |0⟩ at the top, |1⟩ at the bottom. |+⟩ points along the x axis, on the equator." },
  { group: "Quantum", title: "Rabi oscillation", source: "unknown t\nbloch(Ry(t) * ket(\"0\"))", summary: "Ry(t) turns the qubit around the y axis. As t grows, the arrow swings from |0⟩ to |1⟩ and back." },
  { group: "Quantum", title: "Precession around z", source: "unknown t\nbloch(Rz(t) * Ry(pi/3) * ket(\"0\"))", summary: "Ry(π/3) tilts the arrow, then Rz(t) turns it around the z axis. The tilt stays the same, so the chances of 0 and 1 stay the same." },
  { group: "Quantum", title: "Interference: H Z H is X", source: "circuit(1, [H, 1], [Z, 1], [H, 1])", summary: "circuit draws gates on a wire and shows the state after each one. H, then Z, then H acts like X: the two paths interfere, and |0⟩ becomes |1⟩." },
  { group: "Quantum", title: "Interference fringes", source: "unknown x\nplot(probabilities(H * phase(x) * H * ket(\"0\")), 0, 6.28)", summary: "A phase x between two H gates changes the chances of 0 and 1. The two curves trade places as x goes from 0 to 2π, like the fringes of an interferometer." },
  { group: "Quantum", title: "Bell state", source: "circuit(2, [H, 1], [CNOT, 1, 2])", summary: "H then CNOT entangle two qubits into (|00⟩ + |11⟩)/√2. A reading of either qubit gives the same value for both." },
  { group: "Quantum", title: "Partial entanglement", source: "unknown t\nbloch(circuit_state(2, [Ry(t), 1], [CNOT, 1, 2]))", summary: "Ry(t) sets how much the first qubit is in |1⟩ before the CNOT. The arrows shrink inside the spheres as the entanglement grows." },
  { group: "Quantum", title: "GHZ: 3 qubits that agree", source: "circuit(3, [H, 1], [CNOT, 1, 2], [CNOT, 2, 3])", summary: "A GHZ state puts three qubits in (|000⟩ + |111⟩)/√2: all three read 0, or all three read 1." },
  { group: "Quantum", title: "W state", source: "bloch([0, 1, 1, 0, 1, 0, 0, 0] / sqrt(3))", summary: "The W state shares one |1⟩ among three qubits. Unlike GHZ, two qubits stay entangled when the third is lost." },
  { group: "Quantum", title: "Deutsch's algorithm", source: "# f(x) = x is balanced: qubit 1 reads 1\ncircuit(2, [X, 2], [H, 1], [H, 2], [CNOT, 1, 2], [H, 1])", summary: "Deutsch's algorithm tells with one query whether f is constant or balanced. Here f(x) = x is balanced, so qubit 1 reads 1." },
  { group: "Quantum", title: "Teleportation", source: "circuit(3, [\"Ry\", Ry(pi/3), 1], [H, 2], [CNOT, 2, 3], [CNOT, 1, 2], [H, 1], [CNOT, 2, 3], [CZ, 1, 3])", summary: "Teleportation moves the state of qubit 1 to qubit 3, through an entangled pair and two corrections. Qubit 3 ends with the state Ry(π/3)|0⟩ of qubit 1." },
  { group: "Quantum", title: "Grover's search for |101>", source: "o = oracle(\"101\")\nd = diffusion(3)\n\n# Two rounds of oracle and diffusion. Click through the steps\ncircuit(3, [H, 1], [H, 2], [H, 3], [\"Oracle\", o, 1, 2, 3], [\"Diffuse\", d, 1, 2, 3], [\"Oracle\", o, 1, 2, 3], [\"Diffuse\", d, 1, 2, 3])", summary: "Grover's search marks |101⟩ with an oracle, then the diffusion step grows the amplitude of the marked state. After two rounds, |101⟩ reads with a high chance." },
  { group: "Quantum", title: "Fourier transform rainbow", source: "show_state(qft(3) * ket(\"001\"))", summary: "qft gives the quantum Fourier transform. On |001⟩, the output has equal amplitudes whose phases turn by a fixed step, and show_state draws the phases as colors." },

  { group: "Circuits", title: "A resistor alone", source: "resistor(\"a\", \"b\", 4.7e3)", summary: "resistor connects two nodes, a and b, with 4.7 kΩ. The cell draws the part as a schematic." },
  { group: "Circuits", title: "Voltage divider, exact", source: "div = schematic(voltage_source(\"in\", 0, 9), resistor(\"in\", \"out\", 2e3), resistor(\"out\", 0, 1e3), probe(\"out\"))\ndiv\n\n# A third of the input comes out\ntransfer(div, \"out\")", summary: "schematic builds a circuit from parts and nodes. transfer gives the exact output for 9 V across 2 kΩ and 1 kΩ: 3 V, one third of the input." },
  { group: "Circuits", title: "Signal generator", source: "scope(triangle(1, 1e3))", summary: "scope draws a signal over time, like an oscilloscope: here a triangle wave of 1 V at 1 kHz." },
  { group: "Circuits", title: "RC low-pass, square wave in", source: "rc = schematic(voltage_source(\"in\", \"gnd\", square(5, 100)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", \"gnd\", 2e-6), probe(\"in\"), probe(\"out\"))\nscope(rc)", summary: "The capacitor charges through the resistor, so the output rounds the edges of the square wave. scope shows the input and the output." },
  { group: "Circuits", title: "RC high-pass: spikes on edges", source: "cr = schematic(voltage_source(\"in\", 0, square(5, 100)), capacitor(\"in\", \"out\", 1e-6), resistor(\"out\", 0, 1e3), probe(\"in\"), probe(\"out\"))\nscope(cr)", summary: "With the capacitor first, only the changes pass: the output spikes at each edge of the square wave, then decays." },
  { group: "Circuits", title: "RLC ringing at switch-on", source: "rlc = schematic(voltage_source(\"in\", 0, 5), resistor(\"in\", \"a\", 20), inductor(\"a\", \"out\", 10e-3), capacitor(\"out\", 0, 1e-6), probe(\"in\"), probe(\"out\"))\nscope(rlc, 10e-3)", summary: "When the 5 V source switches on, the inductor and capacitor trade energy, so the output rings around 5 V before it settles." },
  { group: "Circuits", title: "Resonance builds up, then steady", source: "# Switch-on shows the build-up, Steady state the end\nL = 10e-3\nC = 1e-6\nf = 1/(2*pi*sqrt(L*C))\ntank = schematic(voltage_source(\"in\", 0, sine(1, f)), resistor(\"in\", \"a\", 5), inductor(\"a\", \"b\", L), capacitor(\"b\", \"out\", C), resistor(\"out\", 0, 5), probe(\"in\"), probe(\"out\"))\nscope(tank, 30/f)", summary: "The source runs at the resonant frequency f = 1/(2π√(LC)). The swing grows for a while, then reaches a steady size." },
  { group: "Circuits", title: "Band-pass keeps one of two tones", source: "mix = schematic(voltage_source(\"a\", 0, sine(1, 1e3)), voltage_source(\"in\", \"a\", sine(1, 5e3)), resistor(\"in\", \"b\", 50), inductor(\"b\", \"c\", 10e-3), capacitor(\"c\", \"out\", 101e-9), resistor(\"out\", 0, 50), probe(\"in\"), probe(\"out\"))\nscope(mix, 4e-3)", summary: "The input mixes 1 kHz and 5 kHz. The LC pair resonates near 5 kHz, so the output keeps that tone and drops the other." },
  { group: "Circuits", title: "Exact transfer function H(s)", source: "rlc = schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"a\", 10), inductor(\"a\", \"out\", 10e-3), capacitor(\"out\", 0, 1e-6))\nH = transfer(rlc, \"out\")\nH", summary: "transfer gives the transfer function H(s) of the circuit as an exact fraction in s." },
  { group: "Diodes and transistors", title: "Half-wave rectifier", source: "# The capacitor holds the peak, less 0.7 V in the diode\nr = schematic(voltage_source(\"in\", 0, sine(10, 50)), diode(\"in\", \"out\"), resistor(\"out\", 0, 1e3), capacitor(\"out\", 0, 47e-6), probe(\"in\"), probe(\"out\"))\nscope(r)", summary: "The diode lets current through in one direction only. The capacitor holds the peak, about 0.7 V below the input peak." },
  { group: "Diodes and transistors", title: "Bridge rectifier", source: "b = schematic(voltage_source(\"a\", \"b\", sine(10, 50)), diode(\"a\", \"out\"), diode(\"b\", \"out\"), diode(0, \"a\"), diode(0, \"b\"), resistor(\"out\", 0, 1e3), capacitor(\"out\", 0, 47e-6), probe(\"a\", \"b\"), probe(\"out\"))\nscope(b)", summary: "Four diodes route both halves of the wave to the output, so the capacitor recharges twice per period." },
  { group: "Diodes and transistors", title: "Zener regulator and LED", source: "unknown t\nz = schematic(voltage_source(\"in\", 0, 9 + 2sin(2*pi*50*t)), resistor(\"in\", \"out\", 220), zener(0, \"out\", 5.1), resistor(\"out\", \"a\", 330), led(\"a\", 0), probe(\"in\"), probe(\"out\"), probe(\"a\"))\nscope(z, 0.1)", summary: "The Zener diode holds the output near 5.1 V while the input swings between 7 and 11 V. The LED behind the output stays lit." },
  { group: "Diodes and transistors", title: "NPN amplifier", source: "# Gain about -R_collector/R_emitter = -4.7. Steady state shows it, once C1 has charged\namp = schematic(voltage_source(\"vcc\", 0, 12), voltage_source(\"in\", 0, sine(0.1, 1e3)), capacitor(\"in\", \"b\", 1e-6), resistor(\"vcc\", \"b\", 47e3), resistor(\"b\", 0, 10e3), resistor(\"vcc\", \"c\", 4.7e3), npn(\"c\", \"b\", \"e\"), resistor(\"e\", 0, 1e3), probe(\"in\"), probe(\"c\"))\nscope(amp)", summary: "The transistor amplifies the small input. The gain is about −R_collector/R_emitter = −4.7, so the output is larger and upside down." },
  { group: "Diodes and transistors", title: "CMOS inverter", source: "inv = schematic(voltage_source(\"vdd\", 0, 5), voltage_source(\"in\", 0, triangle(5, 100)), pmos(\"out\", \"in\", \"vdd\"), nmos(\"out\", \"in\", 0), probe(\"in\"), probe(\"out\"))\nscope(inv)", summary: "A PMOS and an NMOS transistor make an inverter: a low input gives a high output, and a high input a low output." },
  { group: "Diodes and transistors", title: "Two transistors that oscillate", source: "# An astable multivibrator. It has no steady state\nosc = schematic(voltage_source(\"vcc\", 0, 5), resistor(\"vcc\", \"c1\", 1e3), resistor(\"vcc\", \"c2\", 1.1e3), resistor(\"vcc\", \"b1\", 47e3), resistor(\"vcc\", \"b2\", 47e3), capacitor(\"c1\", \"b2\", 1e-6), capacitor(\"c2\", \"b1\", 1e-6), npn(\"c1\", \"b1\", 0), npn(\"c2\", \"b2\", 0), probe(\"c1\"), probe(\"b2\"))\nscope(osc, 0.3)", summary: "Each transistor switches the other off through a capacitor. The circuit never settles, and the collectors swing back and forth." },
  { group: "Op-amps, switches and transformers", title: "Non-inverting amplifier", source: "# An ideal op-amp: transfer gives the exact gain 1 + 9k/1k\namp = schematic(voltage_source(\"in\", 0, sine(0.5, 1e3)), opamp(\"in\", \"fb\", \"out\"), resistor(\"out\", \"fb\", 9e3), resistor(\"fb\", 0, 1e3), probe(\"in\"), probe(\"out\"))\n\ntransfer(amp, \"out\")\n\n# The output is 10 times the input\nscope(amp)", summary: "The op-amp moves its output until both inputs match. The divider feeds back a tenth of the output, so the gain is exactly 10." },
  { group: "Op-amps, switches and transformers", title: "Active low-pass filter", source: "lp = schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"m\", 10e3), opamp(0, \"m\", \"out\"), resistor(\"m\", \"out\", 100e3), capacitor(\"m\", \"out\", 16e-9))\nH = transfer(lp, \"out\")\nH\n\n# The gain drops past 100 Hz\nbode(H)", summary: "An inverting amplifier with a capacitor in its feedback: a gain of −10 at low frequencies, falling past 99 Hz." },
  { group: "Op-amps, switches and transformers", title: "Comparator with rails", source: "# Rails 0 and 5 V: the output saturates, so the op-amp compares\ncmp = schematic(voltage_source(\"in\", 0, triangle(2, 100)), voltage_source(\"ref\", 0, 1), opamp(\"in\", \"ref\", \"out\", 0, 5), probe(\"in\"), probe(\"out\"))\nscope(cmp)", summary: "With rails, the output stays between 0 and 5 V. Without feedback it jumps to a rail each time the input crosses the 1 V reference." },
  { group: "Op-amps, switches and transformers", title: "Capacitor discharge on a switch", source: "# The capacitor starts at 9 V. The switch closes at 2 ms: tau = 1k * 10u = 10 ms\nrc = schematic(capacitor(\"c\", 0, 10e-6, 9), switch(\"c\", \"a\", 2e-3), current_probe(\"a\", \"r\"), resistor(\"r\", 0, 1e3), probe(\"c\"))\nscope(rc, 50e-3)", summary: "The capacitor starts charged at 9 V. When the switch closes, it discharges through the resistor, and the current probe shows 9 mA falling with it." },
  { group: "Op-amps, switches and transformers", title: "Buck converter", source: "# The switch follows a 20 kHz square wave, closed 40% of the time\nbuck = schematic(voltage_source(\"vin\", 0, 12), switch(\"vin\", \"sw\", square(1, 20e3, 0.4)), diode(0, \"sw\"), inductor(\"sw\", \"l\", 470e-6), current_probe(\"l\", \"out\"), capacitor(\"out\", 0, 100e-6), resistor(\"out\", 0, 10), probe(\"sw\"), probe(\"out\"))\nscope(buck, 10e-3)", summary: "A switch chops 12 V and the inductor smooths it: the output settles near 40% of the input, less the diode. Steady state shows the ripple of the inductor current." },
  { group: "Op-amps, switches and transformers", title: "Mains power supply", source: "psu = schematic(voltage_source(\"mains\", 0, sine(325, 50)), transformer(\"mains\", 0, \"a\", \"b\", 20), diode(\"a\", \"out\"), diode(\"b\", \"out\"), diode(0, \"a\"), diode(0, \"b\"), resistor(\"out\", 0, 100), capacitor(\"out\", 0, 2200e-6), probe(\"a\", \"b\"), probe(\"out\"))\nscope(psu, 0.2)", summary: "A 20:1 transformer takes the 325 V peak of the mains down to 16 V, and isolates it. A bridge rectifier and a capacitor make it DC." },
  { group: "Op-amps, switches and transformers", title: "Operating point of a transistor", source: "bias = schematic(voltage_source(\"vcc\", 0, 12), resistor(\"vcc\", \"b\", 47e3), resistor(\"b\", 0, 10e3), resistor(\"vcc\", \"c\", 4.7e3), npn(\"c\", \"b\", \"e\"), resistor(\"e\", 0, 1e3))\nbias\n\n# The voltage of each node\nvoltages(bias)\n\n# The current of each part\ncurrents(bias)", summary: "voltages and currents give the DC operating point as numbers: the bias of an NPN amplifier, with 1.3 mA through the collector." },
  { group: "Series and transforms", title: "Taylor polynomials of sin", source: "unknown x\nplot([sin(x), taylor(sin(x), x, 0, 1), taylor(sin(x), x, 0, 3), taylor(sin(x), x, 0, 5), taylor(sin(x), x, 0, 9)], -7, 7)", summary: "taylor gives the polynomial that matches sin near 0. Each higher degree follows the curve further from 0." },
  { group: "Series and transforms", title: "Partial fractions, then integrate", source: "unknown x\npartfrac(1/(x^3 + 1))\n\n# Simple fractions are easy to integrate\nintegrate(1/(x^3 + 1))", summary: "partfrac splits 1/(x³ + 1) into simpler fractions. integrate uses those fractions to give a log and an arctan." },
  { group: "Series and transforms", title: "Laplace and back", source: "unknown s, t\nF = laplace(t*exp(-2t) + sin(3t), t, s)\nF\n\n# And back\nilaplace(F, s, t)", summary: "laplace turns a function of t into a function of s. ilaplace undoes the transform, and gives back t·e^(−2t) + sin(3t)." },
  { group: "Series and transforms", title: "Exact step response of an RC", source: "# The circuit, and its transfer function H\nunknown s, x\nrc = schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6))\nH = transfer(rc, \"out\")\nH\n\n# H/s is the transform of the output for a 1 V step\ny = ilaplace(H/s, s, x)\ny\n\nplot(y, 0, 0.01)", summary: "H(s)/s is the transform of the output for a 1 V step. ilaplace gives the exact output, which rises toward 1 V with the time constant RC = 2 ms." },
  { group: "Series and transforms", title: "Damped spring: y'' + y'/2 + 4y = 0", source: "unknown t, x\ny(t) = desolve([1, 1/2, 4], 0, [1, 0], t)\ny(t)\n\n# It swings and dies out\nplot(y(x), 0, 12)", summary: "desolve solves the differential equation with y(0) = 1 and y'(0) = 0. The answer is a cosine that shrinks as e^(−t/4)." },
  { group: "Bode plots", title: "Poles and zeros: analog and digital", source: "unknown s\npzmap((s + 1)/(s^2 + s + 4), butter(4, 1000, 8000))\n\n# The exact poles of the first one\npoles((s + 1)/(s^2 + s + 4))", summary: "pzmap draws the poles and zeros of a filter. poles gives the exact poles of (s + 1)/(s² + s + 4)." },
  { group: "Bode plots", title: "RC low-pass: Bode plot and scope", source: "# The corner is at 1/(2*pi*R*C) = 79.6 Hz\nrc = schematic(voltage_source(\"in\", 0, square(5, 20)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6), probe(\"in\"), probe(\"out\"))\nbode(rc, \"out\")\n\n# 20 Hz passes\nscope(rc)\n\n# 500 Hz is smoothed into a small triangle\nscope(schematic(voltage_source(\"in\", 0, square(5, 500)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6), probe(\"in\"), probe(\"out\")))", summary: "bode draws the gain and phase at every frequency. Past the corner at 79.6 Hz, the gain drops. The scope shows a 20 Hz square wave passing, and a 500 Hz one shrinking to a small triangle." },
  { group: "Bode plots", title: "Analog RC vs digital Butterworth", source: "# The same 79.6 Hz cutoff: the analog RC, and digital filters of order 1 and 3 at 8 kHz\nunknown s\ncutoff = approx(500/(2*pi))\nbode(500/(s + 500), butter(1, cutoff, 8000), butter(3, cutoff, 8000))", summary: "butter designs a digital filter. With the same 79.6 Hz cutoff, the 3rd-order filter drops faster than the RC." },
  { group: "Bode plots", title: "Clean a noisy tone with a filter", source: "# A 50 Hz tone with noise\nrate = 4000\ntone = []\nfor k in 1..800\n  tone = append(tone, approx(sin(2*pi*50*k/rate), 6))\nend\nnoisy = add_noise(tone, 0.3, 1)\nscope(noisy, rate)\n\n# A filter that keeps what is below 150 Hz\nlow = butter(4, 150, rate)\nbode(low)\n\n# The filtered tone is clean again, a little late: the phase at 50 Hz\nscope(noisy, filter(low, noisy), rate)", summary: "add_noise blurs a 50 Hz tone. A 4th-order low-pass filter at 150 Hz removes most of the noise, and delays the tone a little." },
  { group: "Bode plots", title: "RLC resonance: the peak grows as R shrinks", source: "unknown s\nrlc(R) = transfer(schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"a\", R), inductor(\"a\", \"out\", 10e-3), capacitor(\"out\", 0, 1e-6)), \"out\")\nbode(rlc(200), rlc(50), rlc(10))", summary: "rlc(R) builds the transfer function for each resistor. A smaller R loses less energy, so the peak at resonance grows taller." },
  { group: "Bode plots", title: "High-pass and low-pass filters", source: "bode(butter(2, 500, 8000), butter(2, 500, 8000, \"high\"))", summary: "butter with \"high\" keeps the frequencies above 500 Hz instead of below. The two curves cross at the cutoff." },
  { group: "Lists", title: "Sums, means and sorting", source: "v = [5, 1, 4, 2, 3]\n[sum(v), mean(v), median(v), min(v), max(v)]\n\nsort(v)\n\n# The running total, and back\ncumsum(v)\n\ndifferences(cumsum(v))", summary: "sum, mean, median, min and max describe a list. cumsum gives the running total, and differences undoes cumsum." },
  { group: "Lists", title: "Evenly spaced lists", source: "linspace(0, 1, 5)\n\n# From 10 down, by 3\nrange(10, 1, -3)", summary: "linspace(0, 1, 5) gives 5 evenly spaced numbers from 0 to 1. range counts from 10 down by 3." },
  { group: "Eigenvalues", title: "Eigenvalues and eigenvectors", source: "unknown x\nm = [[2, 1], [1, 2]]\ncharpoly(m, x)\n\n# The roots of that polynomial\neigenvalues(m)\n\n# Each value with its vectors\neigenvectors(m)\n\n# A rotation by 90°: no real direction stays, so the values are complex\neigenvectors([[0, -1], [1, 0]])", summary: "charpoly gives the polynomial whose roots are the eigenvalues: 1 and 3. A rotation by 90° has the eigenvalues i and −i, so the eigenvectors of the rotation are complex." },
  { group: "Eigenvalues", title: "Matrix exponential: rotations and shears", source: "unknown t\nexpm([[0, t], [-t, 0]])\n\n# e^t times a shear\nexpm(t*[[1, 1], [0, 1]])", summary: "expm gives e to the power of a matrix. The first matrix gives a rotation by t; the second gives e^t times a shear." },
  { group: "Eigenvalues", title: "A qubit evolving: exp(-i*t*X/2)", source: "unknown t\nU = expm(-i*t*X/2)\nU\n\n# The qubit turns around the x axis\nbloch(U * ket(\"0\"))", summary: "expm turns the X gate into a rotation of the qubit by the angle t. The Bloch sphere shows the arrow turn around the x axis." },
  { group: "Numeric methods", title: "Roots and integrals with no exact answer", source: "unknown x\n# A root where the formula changes sign, or by Newton's method from one start\nfzero(cos(x) == x, 0, 1)\n\nfzero(x^5 - x - 1, 1)\n\n# Integrals with no exact antiderivative\nintegral(exp(-x^2), 0, 1)\n\nintegral(sin(x)/x, 1, 2)", summary: "fzero finds a root by bisection between two bounds, or by Newton's method from one start. integral computes an area as a decimal when no exact antiderivative exists." },
  { group: "Numeric methods", title: "A pendulum: ode with two unknowns", source: "unknown t, x, v\n# Angle x and speed v: x' = v, v' = -sin(x). XY on the scope draws the phase portrait\nswing = ode([v, -sin(x)], [2, 0], 0, 20, [x, v])\n\n# One row: time, angle, speed\nswing[101]\n\n# The whole swing\nplot_points(swing, \"angle\", \"speed\")", summary: "ode solves x' = v, v' = −sin(x) step by step. plot_points draws the speed against the angle: a closed loop, because the pendulum swings forever." },
  { group: "Numeric methods", title: "Predators and prey (Lotka-Volterra)", source: "unknown t, y1, y2\nprey = ode([2/3*y1 - 4/3*y1*y2, y1*y2 - y2], [1, 1], 0, 30)\nplot_points(prey, \"prey\", \"predators\")", summary: "The prey grow, the predators eat them, then the predators starve. The populations go around a closed loop." },
  { group: "Numeric methods", title: "A driven first-order system", source: "unknown t, y\n# y' = -2y + sin(3t) from y(0) = 1: the start dies away, the forced wave stays\nplot_points(ode(-2*y + sin(3t), 1, 0, 10))", summary: "y' = −2y + sin(3t) starts at 1. The start dies away, and the output follows the forcing wave." },
  { group: "Modulation", title: "Bits to QAM-16 symbols", source: "qam(text_to_bits(\"Hi\"), 16)", summary: "text_to_bits turns text into bits. qam groups the bits by 4, and maps each group to one of 16 points in the plane." },
  { group: "Modulation", title: "QPSK: exact points", source: "psk([0, 0, 0, 1, 1, 1, 1, 0], 4)", summary: "psk with 4 points maps each pair of bits to a point on the unit circle, with exact coordinates." },
  { group: "Modulation", title: "8-PSK constellation", source: "constellation(psk(random_bits(96, 1), 8))", summary: "constellation draws the symbols as points. 8-PSK puts 8 points on a circle, 3 bits each." },
  { group: "Modulation", title: "Noisy QAM-16 constellation", source: "bits = random_bits(400, 1)\nconstellation(add_noise(qam(bits, 16), 0.2, 2), qam(bits, 16))", summary: "add_noise moves each received symbol away from the ideal point. The receiver picks the closest of the 16 points." },
  { group: "Modulation", title: "QPSK wave with its I and Q", source: "s = psk(random_bits(16, 4), 4)\nscope(modulate(s, 32, 2), modulate(s, 32, 0), modulate(-i*s, 32, 0), 32000)", summary: "modulate turns the symbols into a wave on a carrier. The scope shows the wave, and the in-phase (I) and quadrature (Q) parts of the wave." },
  { group: "Modulation", title: "Send a text with QAM-16", source: "bits = text_to_bits(\"lunar\")\nwave = add_noise(modulate(qam(bits, 16), 16, 2), 0.3)\n\n# Read the text back\nbits_to_text(qam_bits(demodulate(wave, 16, 2), 16))", summary: "The text goes through QAM-16, a carrier and noise. demodulate and qam_bits recover the bits, and bits_to_text gives back the word." },
  { group: "Modulation", title: "Eye diagram through an RC", source: "bits = random_bits(64, 5)\nwave = modulate(psk(bits, 2), 32, 0)\nrc = schematic(voltage_source(\"tx\", 0, samples(wave, 32000)), resistor(\"tx\", \"rx\", 1e3), capacitor(\"rx\", 0, 220e-9), probe(\"rx\"))\n\n# The symbols that arrive, drawn over each other\neye(simulate(rc, length(wave)/32000, 32000), 32)", summary: "eye stacks the received wave one symbol at a time. The RC slows the edges, and the open middle of the eye shows where to read each bit." },
  { group: "Modulation", title: "QAM through an RLC channel", source: "# Send: text to bits, bits to symbols, symbols to a wave\nbits = text_to_bits(\"Moon\")\nsymbols = qam(bits, 16)\nrate = 32000\nwave = modulate(symbols, 32, 4)\n\n# The channel is a circuit. The scope shows what goes in and out\nchannel = schematic(voltage_source(\"tx\", 0, samples(wave, rate)), resistor(\"tx\", \"a\", 10), inductor(\"a\", \"b\", 10e-3), capacitor(\"b\", \"rx\", 158e-9), resistor(\"rx\", 0, 100), probe(\"tx\"), probe(\"rx\"))\nscope(channel)\n\n# Receive: the same steps backwards\nreceived = demodulate(simulate(channel, length(wave)/rate, rate)[2], 32, 4) * 11/10\nconstellation(received, symbols)\n\nbits_to_text(qam_bits(received, 16))", summary: "An RLC circuit acts as the channel between the sender and the receiver. The constellation shows how the channel bends the symbols, and the text still comes through." },

  { group: "Memory", title: "Forget everything", source: "a = 5\nclear\na", summary: "clear forgets every variable, so a has no value after clear." },
];
