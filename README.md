# lunarsolve

A small language for exact math and algebra.

Lunarsolve runs on a lisp VM in Rust, with a plotting notebook.

![The lunarsolve notebook: exact roots, an integral and a Julia set](assets/screenshot.png)

## Install

You need [Rust](https://rustup.rs) and [Node](https://nodejs.org) 22.18 or later. From this folder:

```
cargo install --path app
```

## Use

```
lunarsolve              # start the prompt
lunarsolve file.math    # run a file
lunarsolve --web        # open the notebook with plots, at http://localhost:31416 (the digits of pi)
```

While the notebook runs, AI assistants can connect to it over MCP (HTTP),
at http://localhost:31416/mcp.

## Run in the browser

The whole engine also runs as WebAssembly, so the notebook works as a static page.

```
rustup target add wasm32-unknown-unknown
cargo install wasm-bindgen-cli --version 0.2.129 --locked
cd webui
npm ci
npm run build:static     # writes webui/dist-static/
npx http-server dist-static   # or any static server, under any sub-path
```

Each sheet in `webui/sheets/` gets a short address: `hn.math` opens at `/hn`.

## Language

```julia
# Exact numbers
1/3 + 1/6                  # 1/2
sqrt(8)                    # 2*sqrt(2)
sin(pi/6) + ln(e^2)        # 5/2

# Algebra
unknown x, y
x + x + 3                  # 2*x + 3
2x * 3x**2                 # 6*x^3
(x^2 - 1)/(x - 1)          # x + 1
expand((x + 1)^2)          # x^2 + 2*x + 1

# Equations: solve gives every root, over the complex numbers
solve(x^2 - 5x + 6 == 0)   # [2, 3]
p = x**3 + 2
solve(p == 29)             # [3, -3/2 + 3*sqrt(3)*i/2, -3/2 - 3*sqrt(3)*i/2]
solve(exp(2x) - 3exp(x) + 2 == 0)        # [0, ln(2)]
solve([x + y == 3, x - y == 1], [x, y])  # [[x == 2, y == 1]], one list per solution
solve(x^5 - x - 1 == 0)    # numeric roots when there is no exact one

# Complex numbers (i is the imaginary unit)
(1 + 2i)*(3 - i)           # 5 + 5*i
1/(1 + i)                  # 1/2 - i/2
sqrt(-4)                   # 2*i
exp(i*pi)                  # -1
abs(3 + 4i)                # 5, also re im conj arg

# Calculus
derive(1/x)                # -1/x^2
derive(x^2*y, y)           # x^2
integrate(x*exp(x))        # x*exp(x) - exp(x)
integrate(exp(-x^2), x, -infinity, infinity)   # sqrt(pi)
limit(sin(x)/x, x, 0)      # 1. Also infinity, and "left" or "right" as a side
unknown k, n
sum(k^2, k, 1, n)          # n^3/3 + n^2/2 + n/6
sum(1/k^2, k, 1, infinity) # pi^2/6
max(x - 5, 0)              # relu(x - 5). min and max of unknowns plot, integrate and solve
minimize(x^2 + x)          # [-1/4, [-1/2]]: the value, and where. Also maximize, critical_points
gradient(x^2*y, [x, y])    # [2*x*y, x^2]. Also jacobian, hessian, divergence, curl, laplacian

# Logic: and, or, not, implies, iff work on unknowns too
unknown p, q, a, b, c, d
simplify((p or q) and (p or not q))        # p, by the Quine-McCluskey method
truth_table(p implies q)                   # also karnaugh(formula), up to 4 unknowns
from_minterms([0, 2, 5, 7, 8, 10, 13, 15], [a, b, c, d])   # (b and d) or (not b and not d)
prove(((p implies q) and p) implies q)     # true. find_example(formula) gives values
for_all(n in 0..100, is_prime(n^2 + n + 41))   # false, for example n = 40
there_exists(x, x^2 == 2)                  # true, for example x = -sqrt(2)

# Sets, finite or made of intervals
union({1, 2}, {2, 3})      # {1, 2, 3}. Also intersect, difference, complement, subsets
{k^2 for k in -2..2}       # {0, 1, 4}. With [ ] it makes a list
2 in {1, 2}                # true
solve(x^2 >= 4)            # (-infinity, -2] or [2, infinity)
venn({1, 2, 3}, {3, 4})    # drawn in lunarsolve --web

# Topology, knots and graphs
betti(torus())             # [1, 2, 1]: 1 piece, 2 loops, 1 cavity
homology(klein_bottle())   # [Z, Z + Z/2, 0]
persistence([[0, 0], [1, 0], [1, 1], [0, 1]])  # [dimension, birth, death] of pieces and loops
alexander("trefoil", k)    # k^2 - k + 1
g = graph([[1, 2, 7], [1, 3, 2], [3, 2, 3]])   # edges [from, to, weight]. Draws itself
shortest_path(g, 1, 2)     # [1, 3, 2]. Also spanning_tree, coloring, euler_path

# Probability and statistics
coins = binomial_distribution(20, 1/2)
[expectation(coins), variance(coins)]          # [10, 5]
probability_between(normal(0, 1), -1, 1)       # erf(sqrt(2)/2), approx gives 0.6826894921
linear_fit([[0, 1], [1, 3], [2, 4]], x)        # 3*x/2 + 7/6
bar_plot(frequencies([1, 2, 2, 3]))            # a bar chart. Also histogram(data)
quantile(pareto(2, 1000), 99/100)              # 10000. Also lognormal, gamma_distribution, weibull,
                                               # negative_binomial, exponential, uniform, poisson

# Data: tables, fits and predictions
table = [["year", "sales"], [2024, 120], [2025, 150], [2026, 210]]
                                               # or paste cells from a spreadsheet, or load_table("sales.csv")
column(table, "sales")                         # [120, 150, 210]
fit_distribution([12, 31, 8, 45], lognormal)   # by maximum likelihood. log_likelihood compares fits
regression([0, 1, 2, 3], [1, 3, 4, 9], x, "poisson")   # a formula. Also "gamma", "tweedie", "logistic"
find_minimum((x - 1)^2 + abs(y), [x, y], [5, 5])       # [0, [1, 0]]: the value, and where
totals = random_totals(poisson(3), lognormal(7, 1), 10000)   # sums of a random number of amounts
tail_mean(totals, 99/100)                      # the average of the worst 1%
complete_rows([[100, 150, 165], [110, 170], [120]])    # short rows grow like the older ones (chain ladder)

# Polynomials and groups
factor(x^4 + 4)                                # [[x^2 - 2*x + 2, 1], [x^2 + 2*x + 2, 1]]
gcd(x^2 - 1, x^2 - 3x + 2)                     # x - 1
is_abelian(dihedral_group(3))                  # false. cayley_table shows the whole group

field = grid_map(12, 7, [1, 4], [12, 4], wall([5, 2], [5, 7]), slow(circle([8, 3], 2), 5))
explore(field, "a*", "dijkstra")               # path search, animated. Drag the corners of the shapes

# Finance
spread = call_option(100) - call_option(110)   # + buys, - sells. Also put_option and shares
now = market(100, 90/365, 4/100, 25/100)       # price, years left, rate, volatility
approx(option_price(spread, now), 5)           # 3.5366. american_price allows early exercise
option_plot(spread, now, 3.5)                  # also greeks, breakevens, implied_volatility
stock_value(5, 1/10, 10, 9/100, 2/100)         # discounted cash flows. Also present_value

# Sliders and the last result
price = slider(100, 50, 150)                   # moving it changes the cell and runs the notebook
2*price
ans + 1                                        # 201: ans is the last result

# Integers (any size)
gcd(12, 18, 30)            # 6, also pgcd. lcm and ppcm too
factor(360)                # [[2, 3], [3, 2], [5, 1]]
is_prime(2^61 - 1)         # true
power_mod(4, 13, 497)      # 445
text_to_number("Hi")       # 18537, number_to_text undoes it.
                           # power_mod("Hi", e, n) encrypts a text (RSA)
bezout(240, 46)            # [2, -9, 47], u*a + v*b = g
7 // 2                     # 3: whole-number division, rounds down. / stays exact
-7 // 2                    # -4
xor(12, 10)                # 6, also bitand and bitor, on integers of any size
factorial(50)              # also binomial, fibonacci, totient, divisors, primes

# Vectors and matrices
m = [[1, 2], [3, 4]]
m * m                      # [[7, 10], [15, 22]]
det(m)                     # -2
inverse(m)                 # [[-2, 1], [3/2, -1/2]]
solve(m, [5, 6])           # [-4, 9/2]
det([[a, b], [c, d]])      # a*d - b*c   (with unknown a, b, c, d)
eigenvalues([[2, 1], [1, 2]])    # [1, 3]. Also charpoly(m, x), nullspace(m)
eigenvectors([[2, 1], [1, 2]])   # [[1, [[-1, 1]]], [3, [[1, 1]]]]: [value, [vectors]]
unknown t
expm([[0, t], [-t, 0]])          # e^m: [[cos(t), sin(t)], [-sin(t), cos(t)]]
v = vec3(1, 2, 3)                # the same as [1, 2, 3]. Also vec2, vec4
[v.x, v[2], v.xy, v[2..3]]       # [1, 2, [1, 2], [2, 3]]: components and slices
v*v                              # 14, the dot product. Also dot, cross, norm, normalize
v .* [3, 2, 1]                   # [3, 4, 3], item by item. Also ./ and .^
derive([cos(t), sin(t), t], t)   # [-sin(t), cos(t), 1], item by item: a velocity
m = transform_matrix([1, 2, 3], [0, 0, pi/2], 2)   # 4x4: position, angles about x y z, scale
transform_point(m, [1, 0, 0])    # [1, 4, 3]. inverse(m) goes back
translation(1, 2, 3)*rotation([0, 0, 1], pi/2)     # also scaling, rotation_x, rotation_y, rotation_z

# Plots, in lunarsolve --web
plot(sin(x), x/3)          # or a list: plot([sin(x), x/3])
plot(sin(pi*x), -2, 2)     # from -2 to 2
plot(x^2 + y^2 == 4)       # a circle
plot(x*y)                  # a surface, z = x*y
unknown z
plot(x^2 + y^2 + z^2 == 4) # a sphere

# Heat maps: the color is the value. Point at the map to read it
heatmap(x*exp(-x^2 - y^2), -2, 2)
heatmap(x*y*z)                          # 3 unknowns: a cloud, a surface or cuts, with sliders
heatmap(y, z == x^2 - y^2, -2, 2)       # colors a surface

# Spherical harmonics, exact. theta goes down from the z axis, phi around it
unknown theta, phi
spherical_harmonic(1, 0, theta, phi)    # sqrt(3)*sqrt(1/pi)*cos(theta)/2
plot_spherical(real_harmonic(3, 2, theta, phi))      # an f orbital
plot_spherical(real_harmonic(3, 2, theta, phi), 1)   # the same values on a ball
legendre(3, x)                          # 5*x^3/2 - 3*x/2

# Complex plots
unknown z, c
plot_complex((z^2 - 1)/(z^2 + z + 1))   # domain coloring, drawn by the GPU
fractal(z^2 + c)                        # the Mandelbrot set
fractal(z^2 + (-4/5 + 39/250*i), 300)   # a Julia set, 300 iterations

# Animated plots: a formula with t moves. t runs from 0 to 2*pi seconds, then loops
unknown t
plot(sin(2x + t))                      # a wave, with play, pause and a time slider
plot(sin(x + t), x, -5, 5, t, 0, 3)    # t has a range like any axis
plot(x^2 + y^2 == 2 + sin(t))          # also contours, surfaces and heights
fractal(z^2 + 0.7885*exp(i*t))         # a Julia set that moves. plot_complex too

# Geometry, exact. draw shows it in lunarsolve --web
a = [0, 0]; b = [4, 0]; c = [1, 3]
circumcenter(a, b, c)      # [2, 1]. Also centroid, orthocenter, incenter, midpoint, foot
equation(circle(a, b, c))  # (x - 2)^2 + (y - 1)^2 == 5. circle([0, 0], 2) has a center and a radius
intersect(circle(a, 2), line(a, [1, 1]))   # [[sqrt(2), sqrt(2)], [-sqrt(2), -sqrt(2)]]
area(polygon(a, b, c))     # 6. Also perimeter, distance, angle
tangents([2, 1], circle(a, 1))             # [line(y == 1), line(y == 4*x/3 - 5/3)]
rotate([2, 0], pi/3, a)    # [1, sqrt(3)]. Also reflect, translate, scale, on any shape
draw(polygon(a, b, c), circle(a, b, c), a, b, c)   # drag a, b or c: the notebook follows
points = [[0, 0], [4, 0], [5, 3], [1, 4], [2, 1]]
convex_hull(points)        # a polygon. inside([2, 2], convex_hull(points)) is true
draw(voronoi(points), points)              # also delaunay(points): a list of triangles
unknown a, b, c, d, e, f, u
p = [a, b]; q = [c, d]; r = [e, f]         # any triangle
prove(collinear(circumcenter(p, q, r), centroid(p, q, r), orthocenter(p, q, r)))
                           # true, when [a, b], [c, d], [e, f] are not on one line
locus([u, u^2/4], u)       # x^2 - 4*y == 0: the path of a point. Also eliminate and resultant

# Automata and bits, in lunarsolve --web
automaton(30)                           # a Wolfram rule from one cell, as an image.
                                        # Also automaton(110, 201, 100)
life("glider")                          # Game of Life on the GPU, with play and pause.
                                        # Also "random"
life([[0, 1, 1], [1, 1, 0], [0, 1, 0]], "B36/S23")   # your own start (0 and 1) and rule
bitplot(mod(xor(i, j), j // i) < 1)     # xor-explorer: a condition on the pixel (i, j)
                                        # and the time t
bitplot(xor(i, j) < mod(t, 256), 0, 0, 512)   # start at (0, 0), 512 pixels high. Drag, Ctrl + wheel

# Quantum computing (qubit 1 is the leftmost, amplitudes stay exact)
ket("0+")                  # [sqrt(2)/2, sqrt(2)/2, 0, 0]. Characters 0, 1, +, - and i
H * ket("0")               # gates are matrices: H X Y Z S T CNOT CZ SWAP CCX,
                           # Rx(a) Ry(a) Rz(a) phase(a)
tensor(H, X)               # also on(H, 1, 2), controlled(X, 1, 2, 2), dagger(m),
                           # qft(n), oracle("101"), diffusion(n)
bell = circuit_state(2, [H, 1], [CNOT, 1, 2])   # [sqrt(2)/2, 0, 0, sqrt(2)/2]
probabilities(bell)        # [1/2, 0, 0, 1/2]. measure(bell, 1000) samples, collapse(bell, 1, 0)
circuit(2, [H, 1], [CNOT, 1, 2])   # in --web: the circuit, a click per step, bars and Bloch spheres
bloch(Ry(t) * ket("0"))    # Bloch spheres, animated with t.
                           # show_state(state): bars colored by phase

# Circuits: parts between named nodes, "gnd" or 0 is the ground. 1e-6 is exact
rc = schematic(voltage_source("in", 0, square(5, 100)), resistor("in", "out", 1e3),
               capacitor("out", 0, 2e-6), probe("in"), probe("out"))   # draws it in --web
scope(rc)                  # an oscilloscope: from switch-on, or in steady state. YT, XY
transfer(rc, "out")        # 500/(s + 500), exact. Also inductor, current_source, sine, triangle
simulate(rc, 0.05, 1e3)    # the probes as lists, 1000 samples per second
diode("in", "out")         # anode, cathode. Also led("a", 0)
                           # and zener(0, "out", 5.1), which holds 5.1 V
npn("c", "b", "e", 100)    # collector, base, emitter, gain. Also pnp
nmos("d", "g", "s", 2)     # drain, gate, source, threshold in volts. Also pmos
opamp("in", "fb", "out")   # ideal: transfer gives exact gains. opamp(p, m, out, 15) has
                           # rails at ±15 V, opamp(p, m, out, 0, 5) at 0 and 5 V: a comparator
switch("a", "b", 1e-3)     # closes at 1 ms. switch(a, b, 0, 1e-3) opens at 1 ms,
                           # switch(a, b, square(1, 50e3, 0.4)) follows a PWM wave
capacitor("c", 0, 1e-6, 5) # starts charged at 5 V
current_probe("a", "out")  # a scope channel in amperes, in series between a and out
transformer("in", 0, "s", 0, 10)   # primary in-gnd, secondary s-gnd, 10:1
voltages(rc)               # [[in, 5], [out, 5]]: the DC operating point, exact when linear.
                           # voltages(rc, "out") is 5, currents(rc) the current of each part

# Digital modulation (symbols stay exact)
qam(text_to_bits("Hi"), 16)          # [-1 - 3*i, 3 - 3*i, -1 + 3*i, 3 - i]. Also psk(bits, 4)
wave = modulate(psk(random_bits(32), 4), 32, 2)   # 32 samples and 2 carrier cycles per symbol
back = demodulate(add_noise(wave, 0.2), 32, 2)    # psk_bits(back, 4) gives the bits back
constellation(back)        # I across, Q up. eye(signal, 32): the eye diagram
voltage_source("tx", 0, samples(wave, 32000))     # feeds a wave into a circuit

# Series and transforms
unknown s, t
taylor(sin(x), x, 0, 5)    # x^5/120 - x^3/6 + x
partfrac(1/(x^3 + 1))      # [1/(3*(x + 1)), (-x/3 + 2/3)/(x^2 - x + 1)]:
                           # a list, its sum is the fraction
laplace(sin(3t), t, s)     # 3/(s^2 + 9). ilaplace(1/(s^2 + 3s + 2), s, t) is exp(-t) - exp(-2*t)
desolve([1, 3, 2], 1, [0, 0], t)   # y'' + 3y' + 2y = 1 from y(0) = y'(0) = 0
poles(1/(s^2 + 3s + 2))    # [-2, -1]. zeros(H) too, and pzmap(H) draws them

# Bode plots and digital filters, in lunarsolve --web (frequencies in Hz)
bode(rc, "out")            # gain in dB and phase against a log frequency axis, beside the circuit
f = butter(2, 100, 8000)   # [b, a, 8000]: a Butterworth low-pass, -3 dB at 100 Hz. Also "high"
filter(f, [1, 0, 0, 0])    # runs it on a list of samples.
                           # bode(500/(s + 500), f) draws the circuit and the filter together

# Lists
sum([1, 2, 3])             # 6, also product, mean, median, min, max, cumsum, differences
sort([3, 1, 2])            # [1, 2, 3], also reverse
1..5                       # [1, 2, 3, 4, 5]. range(1, 10, 3) is [1, 4, 7, 10]
linspace(0, 1, 5)          # [0, 1/4, 1/2, 3/4, 1]

# Numeric methods: decimals when exact math gives up
fzero(cos(x) == x, 0, 1)   # 0.7390851332, where it changes sign.
                           # fzero(x^5 - x - 1, 1): Newton from 1
integral(exp(-x^2), 0, 1)  # 0.7468241328
unknown t, y, v
ode(-2y + sin(t), 1, 0, 5) # 101 rows [t, y], y' = -2y + sin(t) from y(0) = 1.
                           # plot_points draws them
ode([v, -sin(x)], [2, 0], 0, 20, [x, v])   # a pendulum: rows [t, x, v]

# Activation functions (exact on numbers, item by item on lists)
relu(-3)                   # 0
sigmoid(0)                 # 1/2
softmax([0, 0])            # [1/2, 1/2]
derive(sigmoid(x))         # (-sigmoid(x) + 1)*sigmoid(x)
plot([relu(x), gelu(x), sigmoid(x)], -4, 4)

# Neural networks, trained in the sheet. The network is a formula: derive it, plot it, run it backwards
net = train_network(sin(x), [x], [[-3, 3]], 4)   # 4 neurons, from 500 random examples in the range
network_error(net, sin(x), [x], [[-3, 3]])       # [mean, largest] distance on inputs it never saw
plot(net, sin(x), -6, 6)                         # outside the range it goes wrong

# Functions
f(n) = n^2 + 1
f(5)                       # 26
derive(f(x))               # 2*x

# Loops and conditions
function sum_even(n)
  total = 0
  for k in 1..n
    if floor(k/2) == k/2
      total = total + k
    end
  end
  return total
end
sum_even(10)               # 30

# Lists
list = [1, x, 3]
list[2]                    # x
length(list)               # 3

# Signal processing
fft([1, 2, 1, 2])          # [6, 0, -2, 0]. Results are rounded to 1e-9
ifft(fft([1, 2, 3]))       # [1, 2, 3]
convolve([1, 2, 3], [1, 1])                  # [1, 3, 5, 3]
moving_average([1, 2, 3, 4], 2)              # [1/2, 3/2, 5/2, 7/2]
filter([1], [1, -1/2], [1, 0, 0, 0])         # [1, 1/2, 1/4, 1/8]
show_image([[[255, 0]], [[0, 255]], [[0, 0]]])    # color: [red, green, blue] matrices
m = load_image("photo.png")     # gray 0..255, longest side at most 256. Files need lunarsolve, not the browser
show_image(convolve2d(m, blur_kernel(5)))    # shown in the web page
v = load_sound("a.wav")         # [sample rate, samples], first 65536 samples
play_sound(v[2], v[1])

# Decimals
approx(sqrt(2))            # 1.414213562 (10 digits). Still an exact rational, printed as a decimal
approx(pi, 30)             # 3.14159265358979323846264338328. Beyond 15 digits only sums, products,
                           # powers, sqrt and pi are exact (pi up to 45 digits); the rest uses f64
approx(exp(i*pi/3))        # 0.5 + 0.8660254038*i
approx(sqrt(2)*x)          # 1.414213562*x. Lists and matrices: item by item
```

The web page shows a "≈" button on each result that is not already a decimal.
It runs `approx(...)` in a new cell.

The "Text" button writes a text cell: Markdown, with LaTeX between `$` or `$$` signs.
A file keeps it as `#` comments, so any cell with only comments shows as text.

`help derive` shows the parameters of a function, with an example.
In the web page, a click on a function in a cell opens the same help in the Docs pane,
on the right.
In the prompt, `help` shows more, `clear` forgets every variable, function, unknown and rule,
and `save("play.math")` writes your session to a file.

## Add a function to the library

Document it where you define it, or the library refuses to load.

In lisp, put `(document ...)` right above `(define math:name ...)`:

```lisp
(document 'name "Group" "name(a, b)" "What it does."
  '(("a" "...") ("b" "..."))
  "an example")
```

In a `.math` file, write `##` lines above the function:

```julia
## Multiplies out products and integer powers.
## formula: the formula to expand
## example: unknown x; expand((x + 1)^3)
## group: Calculus
function expand(formula)
```

Each parameter needs a line.
A helper writes `## internal` and a summary: the Docs pane leaves it out.
Your own programs can use `##` too, and `help` then shows your functions.

## Change the web page

The page lives in `webui/`. `cargo build` bundles it into the program.

```
cd webui
npm test                 # types and unit tests
npm run test:browser     # the page in Chrome, against lunarsolve --web
```

## Connect an agent

claude mcp add --transport http lunarsolve http://localhost:31416/mcp

## License

MIT
