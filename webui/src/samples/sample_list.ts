// Every sample runs alone: it declares its own unknowns and functions.

import { CALCULUS_SAMPLES, FINANCE_SAMPLES, HEATMAP_SAMPLES, STRUCTURE_SAMPLES } from "./math_samples.ts";

export interface Sample {
  group: string;
  title: string;
  source: string;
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
  },
  { group: "Basics", title: "Exact fractions", source: "1/3 + 1/6" },
  { group: "Basics", title: "Square root", source: "sqrt(8)" },
  { group: "Basics", title: "Expand a power", source: "unknown x\nexpand((x + 1)^3)" },
  { group: "Basics", title: "Your own function", source: "f(n) = n^2 + 1\nf(5)" },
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
sum_even(10)`,
  },

  { group: "Algebra", title: "Solve an equation", source: "unknown x\nsolve(x^2 - 5x + 6 == 0)" },
  { group: "Algebra", title: "Solve a formula you named", source: "unknown x\ny = x**3 + 2\nsolve(y == 29)" },
  { group: "Algebra", title: "Solve for x in a formula", source: "unknown x, y\nsolve(y == x**3 + 2, x)" },
  { group: "Algebra", title: "Quadratic formula", source: "unknown x, a, b, c\nsolve(a*x^2 + b*x + c == 0, x)" },
  { group: "Algebra", title: "Fractions, exp and sqrt", source: "unknown x\nsolve(1/x + 1/(x + 1) == 1)\nsolve(exp(2x) - 3exp(x) + 2 == 0)\nsolve(x - 3sqrt(x) + 2 == 0)" },
  { group: "Algebra", title: "System of equations", source: "unknown x, y\nsolve([x + y == 3, x^2 + y^2 == 5])" },
  { group: "Algebra", title: "Numeric roots", source: "unknown x\nsolve(x^5 - x - 1 == 0)" },

  {
    group: "Geometry", title: "Circumcircle and Euler line",
    source: `# Drag a, b or c in the picture
a = [0, 0]; b = [4, 0]; c = [1, 3]
o = circumcenter(a, b, c)
g = centroid(a, b, c)
h = orthocenter(a, b, c)
draw(polygon(a, b, c), circle(a, b, c), line(o, h), a, b, c, o, g, h)`,
  },
  {
    group: "Geometry", title: "Prove the Euler line",
    source: `unknown a, b, c, d, e, f
p = [a, b]; q = [c, d]; r = [e, f]
prove(collinear(circumcenter(p, q, r), centroid(p, q, r), orthocenter(p, q, r)))`,
  },
  {
    group: "Geometry", title: "Parabola as a locus",
    source: `# q is as far from f as from the line. p moves along the line
unknown u, x, y
f = [0, 1]; p = [u, -1]
directrix = line([0, -1], [1, -1])
q = intersect(perpendicular_bisector(f, p), perpendicular(directrix, p))
curve = locus(q, u)
curve
draw(curve, directrix, f)`,
  },
  {
    group: "Geometry", title: "Voronoi cells and convex hull",
    source: `points = [[-2, 1], [0, 2], [2, 2.4], [3, 0], [1, -1], [-1, -0.6], [0.8, 0.7]]
draw(voronoi(points), convex_hull(points), points)`,
  },
  {
    group: "Geometry", title: "Tangents from a point to a circle",
    source: `# Drag p, or the center c
c = [0, 0]; p = [5, 0]
k = circle(c, 3)
draw(k, tangents(p, k), p, c)`,
  },

  { group: "Calculus", title: "Derivative", source: "unknown x\nderive(sin(x)/x)" },
  { group: "Calculus", title: "Integral", source: "unknown x\nintegrate(x*exp(x))" },
  { group: "Calculus", title: "Partial derivative", source: "unknown x, y\nderive(x^2*y, y)" },
  ...CALCULUS_SAMPLES,

  ...STRUCTURE_SAMPLES,
  ...FINANCE_SAMPLES,

  { group: "Plots", title: "Two curves", source: "unknown x\nplot(sin(x), x/3)" },
  { group: "Plots", title: "Circle", source: "unknown x, y\nplot(x^2 + y^2 == 4)" },
  { group: "Plots", title: "Surface", source: "unknown x, y\nplot(x*y^2)" },
  { group: "Plots", title: "Sphere", source: "unknown x, y, z\nplot(x^2 + y^2 + z^2 == 4)" },
  ...HEATMAP_SAMPLES,

  { group: "Animated (t)", title: "Moving wave", source: "unknown x, t\nplot(sin(2x + t), sin(x - t)/2, -5, 5)" },
  { group: "Animated (t)", title: "Breathing circle", source: "unknown x, y, t\nplot(x^2 + y^2 == 2 + sin(t), t, 0, 6.28)" },
  { group: "Animated (t)", title: "Rippling surface", source: "unknown x, y, t\nplot(sin(x + t)*cos(y), -3, 3)" },
  { group: "Animated (t)", title: "Dancing Julia set", source: "unknown z, c, t\nfractal(z^2 + 0.7885*exp(i*t), 200)" },

  { group: "Fractals (GPU)", title: "Mandelbrot set", source: "unknown z, c\nfractal(z^2 + c)" },
  { group: "Fractals (GPU)", title: "Julia set", source: "unknown z, c\nfractal(z^2 + (-4/5 + 39/250*i), 300)" },
  { group: "Fractals (GPU)", title: "Julia set, spirals", source: "unknown z, c\nfractal(z^2 + (-7/10 + 27/100*i), 300)" },
  { group: "Fractals (GPU)", title: "Julia dendrite", source: "unknown z, c\nfractal(z^2 + i, 200)" },
  { group: "Fractals (GPU)", title: "Multibrot, power 3", source: "unknown z, c\nfractal(z^3 + c)" },
  { group: "Fractals (GPU)", title: "Multibrot, power 4", source: "unknown z, c\nfractal(z^4 + c)" },
  { group: "Fractals (GPU)", title: "Domain coloring: rational", source: "unknown z\nplot_complex((z^2 - 1)/(z^2 + z + 1), -3, 3)" },
  { group: "Fractals (GPU)", title: "Domain coloring: sin", source: "unknown z\nplot_complex(sin(z), -4, 4)" },
  { group: "Fractals (GPU)", title: "Domain coloring: essential singularity", source: "unknown z\nplot_complex(exp(1/z), -1, 1)" },

  { group: "Complex numbers", title: "Product", source: "(1 + 2i)*(3 - i)" },
  { group: "Complex numbers", title: "Inverse", source: "1/(1 + i)" },
  { group: "Complex numbers", title: "Root of -4", source: "sqrt(-4)" },
  { group: "Complex numbers", title: "Euler's identity", source: "exp(i*pi)" },
  { group: "Complex numbers", title: "Parts of 3 + 4i", source: "[re(3 + 4i), im(3 + 4i), conj(3 + 4i), arg(3 + 4i)]" },
  { group: "Complex numbers", title: "Modulus", source: "abs(3 + 4i)" },

  { group: "Integers", title: "Greatest common divisor", source: "gcd(12, 18, 30)" },
  { group: "Integers", title: "Factor 2^64 + 1", source: "factor(2^64 + 1)" },
  { group: "Integers", title: "Mersenne prime test", source: "is_prime(2^61 - 1)" },
  { group: "Integers", title: "Primes up to 100", source: "primes(100)" },
  { group: "Integers", title: "Bézout coefficients", source: "bezout(240, 46)" },
  { group: "Integers", title: "Modular power", source: "power_mod(4, 13, 497)" },
  {
    group: "Integers", title: "RSA encryption",
    source: `# Two secret primes give a public key (n, e) and a private key d
p = next_prime(10^30)
q = next_prime(3*10^30)
n = p*q
e = 65537
d = inverse_mod(e, (p - 1)*(q - 1))
cipher = power_mod("Hello RSA", e, n)
print(cipher)
number_to_text(power_mod(cipher, d, n))`,
  },
  { group: "Integers", title: "Factorial", source: "factorial(50)" },
  { group: "Integers", title: "Fibonacci", source: "fibonacci(100)" },
  { group: "Integers", title: "Binomial", source: "binomial(10, 3)" },

  { group: "Matrices", title: "Product", source: "m = [[1, 2], [3, 4]]\nm*m" },
  { group: "Matrices", title: "Determinant", source: "det([[1, 2], [3, 4]])" },
  { group: "Matrices", title: "Inverse", source: "inverse([[1, 2], [3, 4]])" },
  { group: "Matrices", title: "Solve a system", source: "solve([[1, 2], [3, 4]], [5, 6])" },
  { group: "Matrices", title: "Symbolic determinant", source: "unknown a, b, c, d\ndet([[a, b], [c, d]])" },
  { group: "Matrices", title: "Fibonacci by matrix power", source: "[[1, 1], [1, 0]]^10" },
  { group: "Matrices", title: "Cross product", source: "cross([1, 0, 0], [0, 1, 0])" },

  { group: "Signal processing", title: "FFT", source: "fft([1, 2, 3, 4])" },
  { group: "Signal processing", title: "FFT and back", source: "ifft(fft([1, 2, 3, 4]))" },
  { group: "Signal processing", title: "Convolution", source: "convolve([1, 2, 3], [1, 1])" },
  { group: "Signal processing", title: "Moving average", source: "moving_average([1, 2, 3, 4], 2)" },
  { group: "Signal processing", title: "Recursive filter", source: "filter([1], [1, -1/2], [1, 0, 0, 0])" },
  { group: "Signal processing", title: "Image: a ring", source: `${RING_IMAGE}\nshow_image(ring)` },
  { group: "Signal processing", title: "Image: blurred ring", source: `${RING_IMAGE}\nshow_image(convolve2d(ring, blur_kernel(5)))` },
  { group: "Signal processing", title: "Image: edges of a ring", source: `${RING_IMAGE}\nshow_image(convolve2d(ring, sobel_x))` },
  { group: "Signal processing", title: "Sound: square wave", source: `${SQUARE_WAVE}\nplay_sound(make_square_wave(4000, 9), 8000)` },

  { group: "Neural networks", title: "Activation functions", source: "unknown x\nplot(gelu(x), relu(x), sigmoid(x), -4, 4)" },
  { group: "Neural networks", title: "Derivative of sigmoid", source: "unknown x\nderive(sigmoid(x))" },
  { group: "Neural networks", title: "Softmax", source: "softmax([1, 2, 3])" },
  { group: "Neural networks", title: "A tiny layer", source: "W = [[1, -1], [2, 1/2]]\nrelu(W*[1, 2])" },

  { group: "Decimals", title: "Square root of 2", source: "approx(sqrt(2))" },
  { group: "Decimals", title: "Pi to 30 digits", source: "approx(pi, 30)" },
  { group: "Decimals", title: "A complex exponential", source: "approx(exp(i*pi/3))" },
  { group: "Decimals", title: "Numbers inside a formula", source: "unknown x\napprox(sqrt(2)*x + sigmoid(1))" },
  { group: "Decimals", title: "A spectrum", source: "approx(fft([1, 2, 3]))" },

  { group: "Bits and automata", title: "Whole-number division", source: "[7 // 2, -7 // 2, 7 // -2]" },
  { group: "Bits and automata", title: "Exact bits", source: "[xor(12, 10), bitand(12, 10), bitor(12, 10), xor(2^80, 2^80 + 3)]" },
  { group: "Bits and automata", title: "Rule 30", source: "automaton(30)" },
  { group: "Bits and automata", title: "Rule 90 (Sierpinski)", source: "automaton(90)" },
  { group: "Bits and automata", title: "Rule 110", source: "automaton(110, 201, 100)" },
  { group: "Bits and automata", title: "Life: a glider", source: "life(\"glider\")" },
  { group: "Bits and automata", title: "Life: random soup", source: "life(\"random\")" },
  { group: "Bits and automata", title: "Life: R-pentomino", source: "life([[0, 1, 1], [1, 1, 0], [0, 1, 0]])" },
  { group: "Bits and automata", title: "Life: HighLife (B36/S23)", source: "life(\"random\", \"B36/S23\")" },
  { group: "Bits and automata", title: "Life: Day and Night (B3678/S34678)", source: "life(\"random\", \"B3678/S34678\")" },

  // From github.com/antoineMoPa/xor-explorer. bitplot(formula, i, j, size) starts at the cell (i, j) of the bottom left corner, size cells high.
  { group: "Bit plots (GPU)", title: "Square-Tile-Fractal", source: "bitplot(xor(i, j) - i < 1)" },
  { group: "Bit plots (GPU)", title: "Square-Tile-Fractal, with time", source: "bitplot(xor(i, j) - i < mod(t, 5000), 0, 0, 4096)" },
  { group: "Bit plots (GPU)", title: "XOR rocket", source: "bitplot(xor(i, j) * i < 1 + mod(t, 10000), -500, 0, 640)" },
  { group: "Bit plots (GPU)", title: "Lines", source: "bitplot(xor(i, j) * mod(i, j) > t)" },
  { group: "Bit plots (GPU)", title: "Triangles", source: "bitplot(xor(i, j) // mod(i, j) < 1)" },
  { group: "Bit plots (GPU)", title: "Sierpinski", source: "bitplot(xor(i, j) // (i + j) < 1)" },
  { group: "Bit plots (GPU)", title: "Multitexture, origin", source: "bitplot(mod(xor(i, j), j // i) < 1)" },
  { group: "Bit plots (GPU)", title: "Multitexture, city", source: "bitplot(mod(xor(i, j), j // i) < 1, 2390, 34495, 640)" },
  { group: "Bit plots (GPU)", title: "Multitexture, city 2", source: "bitplot(mod(xor(i, j), j // i) < 1, -4029, -20501, 160)" },
  { group: "Bit plots (GPU)", title: "Multitexture, stars", source: "bitplot(mod(xor(i, j), j // i) < 1, 97, 140506, 640)" },
  { group: "Bit plots (GPU)", title: "It's alive!", source: "bitplot(xor(i, j) == mod(i // j * t // 100, 1000), 0, -100, 320)" },
  { group: "Bit plots (GPU)", title: "Weird tree", source: "bitplot(xor(i, j) - i < bitor(j, bitand(i, j // 2)))" },

  { group: "Quantum", title: "A qubit in superposition", source: "H * ket(\"0\")" },
  { group: "Quantum", title: "Measure a coin 1000 times", source: "measure(ket(\"+\"), 1000)" },
  { group: "Quantum", title: "Bloch sphere of |+>", source: "bloch(ket(\"+\"))" },
  { group: "Quantum", title: "Rabi oscillation", source: "unknown t\nbloch(Ry(t) * ket(\"0\"))" },
  { group: "Quantum", title: "Precession around z", source: "unknown t\nbloch(Rz(t) * Ry(pi/3) * ket(\"0\"))" },
  { group: "Quantum", title: "Interference: H Z H is X", source: "circuit(1, [H, 1], [Z, 1], [H, 1])" },
  { group: "Quantum", title: "Interference fringes", source: "unknown x\nplot(probabilities(H * phase(x) * H * ket(\"0\")), 0, 6.28)" },
  { group: "Quantum", title: "Bell state", source: "circuit(2, [H, 1], [CNOT, 1, 2])" },
  { group: "Quantum", title: "Partial entanglement", source: "unknown t\nbloch(circuit_state(2, [Ry(t), 1], [CNOT, 1, 2]))" },
  { group: "Quantum", title: "GHZ: 3 qubits that agree", source: "circuit(3, [H, 1], [CNOT, 1, 2], [CNOT, 2, 3])" },
  { group: "Quantum", title: "W state", source: "bloch([0, 1, 1, 0, 1, 0, 0, 0] / sqrt(3))" },
  { group: "Quantum", title: "Deutsch's algorithm", source: "# f(x) = x is balanced: qubit 1 reads 1\ncircuit(2, [X, 2], [H, 1], [H, 2], [CNOT, 1, 2], [H, 1])" },
  { group: "Quantum", title: "Teleportation", source: "circuit(3, [\"Ry\", Ry(pi/3), 1], [H, 2], [CNOT, 2, 3], [CNOT, 1, 2], [H, 1], [CNOT, 2, 3], [CZ, 1, 3])" },
  { group: "Quantum", title: "Grover's search for |101>", source: "o = oracle(\"101\")\nd = diffusion(3)\ncircuit(3, [H, 1], [H, 2], [H, 3], [\"Oracle\", o, 1, 2, 3], [\"Diffuse\", d, 1, 2, 3], [\"Oracle\", o, 1, 2, 3], [\"Diffuse\", d, 1, 2, 3])" },
  { group: "Quantum", title: "Fourier transform rainbow", source: "show_state(qft(3) * ket(\"001\"))" },

  { group: "Circuits", title: "A resistor alone", source: "resistor(\"a\", \"b\", 4.7e3)" },
  { group: "Circuits", title: "Voltage divider, exact", source: "div = schematic(voltage_source(\"in\", 0, 9), resistor(\"in\", \"out\", 2e3), resistor(\"out\", 0, 1e3), probe(\"out\"))\ndiv\ntransfer(div, \"out\")" },
  { group: "Circuits", title: "Signal generator", source: "scope(triangle(1, 1e3))" },
  { group: "Circuits", title: "RC low-pass, square wave in", source: "rc = schematic(voltage_source(\"in\", \"gnd\", square(5, 100)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", \"gnd\", 2e-6), probe(\"in\"), probe(\"out\"))\nscope(rc)" },
  { group: "Circuits", title: "RC high-pass: spikes on edges", source: "cr = schematic(voltage_source(\"in\", 0, square(5, 100)), capacitor(\"in\", \"out\", 1e-6), resistor(\"out\", 0, 1e3), probe(\"in\"), probe(\"out\"))\nscope(cr)" },
  { group: "Circuits", title: "RLC ringing at switch-on", source: "rlc = schematic(voltage_source(\"in\", 0, 5), resistor(\"in\", \"a\", 20), inductor(\"a\", \"out\", 10e-3), capacitor(\"out\", 0, 1e-6), probe(\"in\"), probe(\"out\"))\nscope(rlc, 10e-3)" },
  { group: "Circuits", title: "Resonance builds up, then steady", source: "# Switch-on shows the build-up, Steady state the end\nL = 10e-3\nC = 1e-6\nf = 1/(2*pi*sqrt(L*C))\ntank = schematic(voltage_source(\"in\", 0, sine(1, f)), resistor(\"in\", \"a\", 5), inductor(\"a\", \"b\", L), capacitor(\"b\", \"out\", C), resistor(\"out\", 0, 5), probe(\"in\"), probe(\"out\"))\nscope(tank, 30/f)" },
  { group: "Circuits", title: "Band-pass keeps one of two tones", source: "mix = schematic(voltage_source(\"a\", 0, sine(1, 1e3)), voltage_source(\"in\", \"a\", sine(1, 5e3)), resistor(\"in\", \"b\", 50), inductor(\"b\", \"c\", 10e-3), capacitor(\"c\", \"out\", 101e-9), resistor(\"out\", 0, 50), probe(\"in\"), probe(\"out\"))\nscope(mix, 4e-3)" },
  { group: "Circuits", title: "Exact transfer function H(s)", source: "rlc = schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"a\", 10), inductor(\"a\", \"out\", 10e-3), capacitor(\"out\", 0, 1e-6))\nH = transfer(rlc, \"out\")\nH" },
  { group: "Diodes and transistors", title: "Half-wave rectifier", source: "# The capacitor holds the peak, less 0.7 V in the diode\nr = schematic(voltage_source(\"in\", 0, sine(10, 50)), diode(\"in\", \"out\"), resistor(\"out\", 0, 1e3), capacitor(\"out\", 0, 47e-6), probe(\"in\"), probe(\"out\"))\nscope(r)" },
  { group: "Diodes and transistors", title: "Bridge rectifier", source: "b = schematic(voltage_source(\"a\", \"b\", sine(10, 50)), diode(\"a\", \"out\"), diode(\"b\", \"out\"), diode(0, \"a\"), diode(0, \"b\"), resistor(\"out\", 0, 1e3), capacitor(\"out\", 0, 47e-6), probe(\"a\", \"b\"), probe(\"out\"))\nscope(b)" },
  { group: "Diodes and transistors", title: "Zener regulator and LED", source: "unknown t\nz = schematic(voltage_source(\"in\", 0, 9 + 2sin(2*pi*50*t)), resistor(\"in\", \"out\", 220), zener(0, \"out\", 5.1), resistor(\"out\", \"a\", 330), led(\"a\", 0), probe(\"in\"), probe(\"out\"), probe(\"a\"))\nscope(z, 0.1)" },
  { group: "Diodes and transistors", title: "NPN amplifier", source: "# Gain about -R_collector/R_emitter = -4.7. Steady state shows it, once C1 has charged\namp = schematic(voltage_source(\"vcc\", 0, 12), voltage_source(\"in\", 0, sine(0.1, 1e3)), capacitor(\"in\", \"b\", 1e-6), resistor(\"vcc\", \"b\", 47e3), resistor(\"b\", 0, 10e3), resistor(\"vcc\", \"c\", 4.7e3), npn(\"c\", \"b\", \"e\"), resistor(\"e\", 0, 1e3), probe(\"in\"), probe(\"c\"))\nscope(amp)" },
  { group: "Diodes and transistors", title: "CMOS inverter", source: "inv = schematic(voltage_source(\"vdd\", 0, 5), voltage_source(\"in\", 0, triangle(5, 100)), pmos(\"out\", \"in\", \"vdd\"), nmos(\"out\", \"in\", 0), probe(\"in\"), probe(\"out\"))\nscope(inv)" },
  { group: "Diodes and transistors", title: "Two transistors that oscillate", source: "# An astable multivibrator. It has no steady state\nosc = schematic(voltage_source(\"vcc\", 0, 5), resistor(\"vcc\", \"c1\", 1e3), resistor(\"vcc\", \"c2\", 1.1e3), resistor(\"vcc\", \"b1\", 47e3), resistor(\"vcc\", \"b2\", 47e3), capacitor(\"c1\", \"b2\", 1e-6), capacitor(\"c2\", \"b1\", 1e-6), npn(\"c1\", \"b1\", 0), npn(\"c2\", \"b2\", 0), probe(\"c1\"), probe(\"b2\"))\nscope(osc, 0.3)" },
  { group: "Series and transforms", title: "Taylor polynomials of sin", source: "unknown x\nplot([sin(x), taylor(sin(x), x, 0, 1), taylor(sin(x), x, 0, 3), taylor(sin(x), x, 0, 5), taylor(sin(x), x, 0, 9)], -7, 7)" },
  { group: "Series and transforms", title: "Partial fractions, then integrate", source: "unknown x\npartfrac(1/(x^3 + 1))\nintegrate(1/(x^3 + 1))" },
  { group: "Series and transforms", title: "Laplace and back", source: "unknown s, t\nF = laplace(t*exp(-2t) + sin(3t), t, s)\nF\nilaplace(F, s, t)" },
  { group: "Series and transforms", title: "Exact step response of an RC", source: "# H(s)/s is the transform of the output for a 1 V step\nunknown s, x\nrc = schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6))\nH = transfer(rc, \"out\")\ny = ilaplace(H/s, s, x)\ny\nplot(y, 0, 0.01)" },
  { group: "Series and transforms", title: "Damped spring: y'' + y'/2 + 4y = 0", source: "unknown t, x\ny = desolve([1, 1/2, 4], 0, [1, 0], t)\ny\nplot(replace(y, t, x), 0, 12)" },
  { group: "Bode plots", title: "Poles and zeros: analog and digital", source: "unknown s\npzmap((s + 1)/(s^2 + s + 4), butter(4, 1000, 8000))\npoles((s + 1)/(s^2 + s + 4))" },
  { group: "Bode plots", title: "RC low-pass: Bode plot and scope", source: "# The corner is at 1/(2*pi*R*C) = 79.6 Hz\nrc = schematic(voltage_source(\"in\", 0, square(5, 20)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6), probe(\"in\"), probe(\"out\"))\nbode(rc, \"out\")\n# 20 Hz passes, 500 Hz is smoothed into a small triangle\nscope(rc)\nscope(schematic(voltage_source(\"in\", 0, square(5, 500)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6), probe(\"in\"), probe(\"out\")))" },
  { group: "Bode plots", title: "Analog RC vs digital Butterworth", source: "# The same 79.6 Hz cutoff: the analog RC, and digital filters of order 1 and 3 at 8 kHz\nunknown s\ncutoff = approx(500/(2*pi))\nbode(500/(s + 500), butter(1, cutoff, 8000), butter(3, cutoff, 8000))" },
  { group: "Bode plots", title: "Clean a noisy tone with a filter", source: "rate = 4000\ntone = []\nfor k in 1..800\n  tone = append(tone, approx(sin(2*pi*50*k/rate), 6))\nend\nnoisy = add_noise(tone, 0.3, 1)\nlow = butter(4, 150, rate)\nbode(low)\n# The filtered tone is clean again, a little late: the phase at 50 Hz\nscope(noisy, filter(low, noisy), rate)" },
  { group: "Bode plots", title: "RLC resonance: the peak grows as R shrinks", source: "unknown s\nrlc(R) = transfer(schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"a\", R), inductor(\"a\", \"out\", 10e-3), capacitor(\"out\", 0, 1e-6)), \"out\")\nbode(rlc(200), rlc(50), rlc(10))" },
  { group: "Bode plots", title: "High-pass and low-pass filters", source: "bode(butter(2, 500, 8000), butter(2, 500, 8000, \"high\"))" },
  { group: "Lists", title: "Sums, means and sorting", source: "v = [5, 1, 4, 2, 3]\n[sum(v), mean(v), median(v), min(v), max(v)]\nsort(v)\ncumsum(v)\ndifferences(cumsum(v))" },
  { group: "Lists", title: "Evenly spaced lists", source: "linspace(0, 1, 5)\nrange(10, 1, -3)" },
  { group: "Eigenvalues", title: "Eigenvalues and eigenvectors", source: "unknown x\nm = [[2, 1], [1, 2]]\ncharpoly(m, x)\neigenvalues(m)\neigenvectors(m)\neigenvectors([[0, -1], [1, 0]])" },
  { group: "Eigenvalues", title: "Matrix exponential: rotations and shears", source: "unknown t\nexpm([[0, t], [-t, 0]])\nexpm(t*[[1, 1], [0, 1]])" },
  { group: "Eigenvalues", title: "A qubit evolving: exp(-i*t*X/2)", source: "unknown t\nU = expm(-i*t*X/2)\nU\nbloch(U * ket(\"0\"))" },
  { group: "Numeric methods", title: "Roots and integrals with no exact answer", source: "unknown x\n# A root where the formula changes sign, or by Newton's method from one start\nfzero(cos(x) == x, 0, 1)\nfzero(x^5 - x - 1, 1)\n# Integrals with no exact antiderivative\nintegral(exp(-x^2), 0, 1)\nintegral(sin(x)/x, 1, 2)" },
  { group: "Numeric methods", title: "A pendulum: ode with two unknowns", source: "unknown t, x, v\n# Angle x and speed v: x' = v, v' = -sin(x). XY on the scope draws the phase portrait\nswing = ode([v, -sin(x)], [2, 0], 0, 20, [x, v])\nswing[101]\nplot_points(swing, \"angle\", \"speed\")" },
  { group: "Numeric methods", title: "Predators and prey (Lotka-Volterra)", source: "unknown t, y1, y2\nprey = ode([2/3*y1 - 4/3*y1*y2, y1*y2 - y2], [1, 1], 0, 30)\nplot_points(prey, \"prey\", \"predators\")" },
  { group: "Numeric methods", title: "A driven first-order system", source: "unknown t, y\n# y' = -2y + sin(3t) from y(0) = 1: the start dies away, the forced wave stays\nplot_points(ode(-2*y + sin(3t), 1, 0, 10))" },
  { group: "Modulation", title: "Bits to QAM-16 symbols", source: "qam(text_to_bits(\"Hi\"), 16)" },
  { group: "Modulation", title: "QPSK: exact points", source: "psk([0, 0, 0, 1, 1, 1, 1, 0], 4)" },
  { group: "Modulation", title: "8-PSK constellation", source: "constellation(psk(random_bits(96, 1), 8))" },
  { group: "Modulation", title: "Noisy QAM-16 constellation", source: "bits = random_bits(400, 1)\nconstellation(add_noise(qam(bits, 16), 0.2, 2), qam(bits, 16))" },
  { group: "Modulation", title: "QPSK wave with its I and Q", source: "s = psk(random_bits(16, 4), 4)\nscope(modulate(s, 32, 2), modulate(s, 32, 0), modulate(-i*s, 32, 0), 32000)" },
  { group: "Modulation", title: "Send a text with QAM-16", source: "bits = text_to_bits(\"lunar\")\nwave = add_noise(modulate(qam(bits, 16), 16, 2), 0.3)\nbits_to_text(qam_bits(demodulate(wave, 16, 2), 16))" },
  { group: "Modulation", title: "Eye diagram through an RC", source: "bits = random_bits(64, 5)\nwave = modulate(psk(bits, 2), 32, 0)\nrc = schematic(voltage_source(\"tx\", 0, samples(wave, 32000)), resistor(\"tx\", \"rx\", 1e3), capacitor(\"rx\", 0, 220e-9), probe(\"rx\"))\neye(simulate(rc, length(wave)/32000, 32000), 32)" },
  { group: "Modulation", title: "QAM through an RLC channel", source: "# The scope shows what goes in and out of the channel\nbits = text_to_bits(\"Moon\")\nsymbols = qam(bits, 16)\nrate = 32000\nwave = modulate(symbols, 32, 4)\nchannel = schematic(voltage_source(\"tx\", 0, samples(wave, rate)), resistor(\"tx\", \"a\", 10), inductor(\"a\", \"b\", 10e-3), capacitor(\"b\", \"rx\", 158e-9), resistor(\"rx\", 0, 100), probe(\"tx\"), probe(\"rx\"))\nscope(channel)\nreceived = demodulate(simulate(channel, length(wave)/rate, rate)[2], 32, 4) * 11/10\nconstellation(received, symbols)\nbits_to_text(qam_bits(received, 16))" },

  { group: "Memory", title: "Forget everything", source: "a = 5\nclear\na" },
];
