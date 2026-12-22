// Samples of logic, sets, topology, graphs and exact calculus.

import type { Sample } from "./sample_list.ts";

export const CALCULUS_SAMPLES: Sample[] = [
  { group: "Calculus", title: "Limits", source: "unknown x\nlimit(sin(x)/x, x, 0)\n\n# The definition of e\nlimit((1 + 1/x)^x, x, infinity)\n\n# Infinity minus infinity can be finite\nlimit(sqrt(x^2 + x) - x, x, infinity)", summary: "limit finds where a formula goes near a point or at infinity. sin(x)/x goes to 1, (1 + 1/x)^x goes to e, and √(x² + x) − x goes to 1/2." },
  { group: "Calculus", title: "Area under the bell curve", source: "unknown x\nplot(exp(-x^2), -3, 3)\n\n# The curve never ends, but its area is finite\nintegrate(exp(-x^2), x, -infinity, infinity)", summary: "The curve e^(−x²) never reaches zero, yet the area under the whole curve is finite: √π." },
  { group: "Calculus", title: "Sums with a closed form", source: "unknown k, n\nsum(k^2, k, 1, n)\n\n# Infinitely many terms\nsum(1/k^2, k, 1, infinity)\n\n# The terms cancel two by two\nsum(1/(k*(k + 1)), k, 1, n)", summary: "sum gives a formula in n for a sum of n terms. The squares add up to n(n + 1)(2n + 1)/6, the infinite sum of 1/k² is π²/6, and 1/(k(k + 1)) telescopes to n/(n + 1)." },
  { group: "Calculus", title: "Gradient, curl and laplacian", source: "unknown x, y, z\ngradient(x^2*y*z, [x, y, z])\n\n# A flow that turns around z\ncurl([-y, x, 0], [x, y, z])\n\n# Zero: the logarithm of the distance is harmonic\nlaplacian(ln(x^2 + y^2), [x, y])", summary: "gradient, curl and laplacian work on formulas in several variables. The field [−y, x, 0] turns around the z axis, so the curl points along z. ln(x² + y²) has a laplacian of 0." },
  { group: "Calculus", title: "The largest box from a sheet", source: "# Cut squares of side x from the corners of a 10 by 16 sheet, then fold\nunknown x\nvolume = x*(10 - 2x)*(16 - 2x)\nplot(volume, 0, 5)\n\n# The top of the curve\nmaximize(volume, x, interval(0, 5))", summary: "Cut a square of side x from each corner of a 10 by 16 sheet, and fold the sides up. maximize finds the largest volume, 144, at x = 2." },
];

export const HEATMAP_SAMPLES: Sample[] = [
  { group: "Heat maps", title: "A function and its derivatives", source: "unknown x, y\nf = x*exp(-x^2 - y^2)\nheatmap(f, -2, 2)\n\n# Its slope along x\nheatmap(derive(f, x), -2, 2)\n\n# Its slope along y\nheatmap(derive(f, y), -2, 2)", summary: "heatmap colors each point of the plane by the value of a formula: blue below zero, red above. The two derivatives show where the function rises and falls." },
  { group: "Heat maps", title: "Ripples that move", source: "unknown x, y, t\nheatmap(sin(x^2 + y^2 - t), -4, 4)", summary: "With an unknown t, the heat map plays as an animation. sin(x² + y² − t) draws rings that move outward as t grows." },
  { group: "Heat maps", title: "Waves in a box", source: "# Move the cuts with the sliders, or switch to the surface\nunknown x, y, z\nheatmap(sin(x)*cos(y) + sin(y)*cos(z) + sin(z)*cos(x))", summary: "With three unknowns, heatmap fills a box. Sliders move the cutting planes, and a switch shows the surfaces of equal value instead." },
  { group: "Heat maps", title: "Slope of a surface", source: "unknown x, y, z\nf = x*exp(-x^2 - y^2)\nslope = sqrt(derive(f, x)^2 + derive(f, y)^2)\nheatmap(slope, z == 3*f, -2, 2)", summary: "The colors show the slope of f, the length of the gradient, painted on the surface z = 3f. The steep rings around the bump light up." },
  { group: "Spherical harmonics", title: "An f orbital", source: "unknown theta, phi\nY = real_harmonic(3, 2, theta, phi)\nY\n\n# Its size in each direction\nplot_spherical(Y)", summary: "real_harmonic(3, 2) gives the shape of an f orbital. plot_spherical draws the value in every direction: one color for the positive lobes, another for the negative ones." },
  { group: "Spherical harmonics", title: "On a ball", source: "unknown theta, phi\nplot_spherical(real_harmonic(5, 3, theta, phi), 1)", summary: "With a radius as second argument, plot_spherical paints the harmonic on a ball instead of stretching the shape." },
  { group: "Spherical harmonics", title: "A ball that rings", source: "unknown theta, phi, t\nwave = real_harmonic(4, 2, theta, phi)*cos(t)\nplot_spherical(wave, 1 + wave/2)", summary: "The harmonic times cos(t) moves the surface of the ball in and out, like a vibration mode of a bell." },
  { group: "Spherical harmonics", title: "Complex harmonic", source: "unknown theta, phi\nspherical_harmonic(2, 1, theta, phi)", summary: "spherical_harmonic gives the complex form, with e^(iφ) for the turn around the z axis. real_harmonic combines two of them into a real function." },
  { group: "Spherical harmonics", title: "Electron cloud, 3d orbital", source: "unknown x, y, z\nr = sqrt(x^2 + y^2 + z^2)\npsi = (3*z^2 - r^2)*exp(-r/3)\nheatmap(psi, -15, 15)", summary: "ψ = (3z² − r²)·e^(−r/3) has the angles of a 3d orbital with a radial part. The heat map in 3D shows the two lobes and the ring around them." },
];

export const STRUCTURE_SAMPLES: Sample[] = [
  {
    group: "Probability", title: "Bell curves",
    source: `unknown x
short = normal(0, 1)
wide = normal(1, 2)
plot(density(short, x), density(wide, x), cumulative(short, x), -6, 6)

# The chance to be within 2 of the mean
approx(probability_between(short, -2, 2))`,
    summary: "normal(mean, deviation) builds a distribution. density gives the bell curve, cumulative the probability up to x. About 95% of the standard normal lies between −2 and 2.",
  },
  {
    group: "Probability", title: "Toss 20 coins, 2000 times",
    source: `coins = binomial_distribution(20, 1/2)
rolls = random_sample(coins, 2000)
bar_plot(frequencies(rolls))

# What the theory expects
bar_plot(coins)

# The average of the rolls, and the exact one
[approx(mean(rolls), 4), expectation(coins)]`,
    summary: "random_sample draws 2000 results of 20 coin tosses. The bar plot of the frequencies takes the shape of the exact binomial distribution, and the mean of the samples comes close to the expectation, 10.",
  },
  {
    group: "Probability", title: "Exact curve and trend through points",
    source: `unknown x
data = [[0, 0], [1, 1], [2, 1], [3, 4], [4, 3], [5, 6]]
plot(interpolate(data, x), linear_fit(data, x), 0, 5)`,
    summary: "interpolate builds the polynomial that passes through every point. linear_fit draws the straight line closest to the points.",
  },

  { group: "Algebra of structures", title: "Factor polynomials", source: "unknown x, y\nfactor(x^4 + 4)\n\n# Two unknowns\nfactor(x^6 - y^6)\n\n# The factor that both share\ngcd(x^2 - 1, x^2 - 3x + 2)", summary: "factor splits x⁴ + 4 into (x² − 2x + 2)(x² + 2x + 2), and x⁶ − y⁶ into four factors. gcd finds the common factor x − 1." },
  { group: "Algebra of structures", title: "Symmetries of a triangle", source: "group = dihedral_group(3)\ngroup\n\n# Every product of two symmetries\ncayley_table(group)\n\n# The order matters: turn then flip is not flip then turn\nis_abelian(group)", summary: "dihedral_group(3) holds the 6 symmetries of a triangle: 3 rotations and 3 flips. The Cayley table shows every product, and the group is not abelian: the order of two moves matters." },
  { group: "Algebra of structures", title: "The best fractions for pi", source: "terms = continued_fraction(pi, 6)\nterms\n\n# Stop after each term: the fractions get closer to pi\nconvergents(terms)", summary: "continued_fraction writes π as [3; 7, 15, 1, 292, …]. The convergents 22/7 and 355/113 come out of these terms, and they are the best fractions for their size." },

  { group: "Logic", title: "Truth table", source: "unknown p, q\ntruth_table([p implies q, not q implies not p])", summary: "truth_table lists every value of p and q. The columns of p ⇒ q and of not q ⇒ not p match: a statement and its contrapositive say the same." },
  {
    group: "Logic", title: "Karnaugh map (Quine-McCluskey)",
    source: `unknown a, b, c, d
f = from_minterms([0, 2, 5, 7, 8, 10, 13, 15], [a, b, c, d])
f

# The same function as a map: each group is a term
karnaugh(f, [a, b, c, d])`,
    summary: "from_minterms builds a function of four variables from the rows where the function is true. The Karnaugh map groups those rows into the shortest formula.",
  },
  { group: "Logic", title: "Simplify and prove", source: "unknown p, q\nsimplify((p or q) and (p or not q))\n\n# True for all values of p and q\nprove(((p implies q) and p) implies q)\n\n# Values that make a formula true\nfind_example(not (p implies q))", summary: "simplify reduces (p or q) and (p or not q) to p. prove checks that modus ponens always holds. find_example gives the values that make p ⇒ q false: p true, q false." },
  {
    group: "Logic", title: "For all, there exists",
    source: `# Euler's formula gives primes, until it does not
for_all(n in 0..100, is_prime(n^2 + n + 41))

# Over all the real numbers
unknown x
for_all(x, x^2 >= 0)

# One example is enough
there_exists(x, x^2 == 2)`,
    summary: "for_all tests a claim on every n from 0 to 100: n² + n + 41 is prime up to n = 39, and fails at n = 40. With an unknown, for_all and there_exists reason on every real x.",
  },

  {
    group: "Logic", title: "One delivery price for every parcel",
    source: `# A shop's delivery contract charges $3 plus $2 per kilogram.
# Parcels weigh between 0 and 2 kg. What flat delivery price covers every parcel?
unknown price
delivery_cost(kg) = 3 + 2*kg
covers_cost(price) = ∀kg: (kg >= 0 and kg <= 2) implies price >= delivery_cost(kg)
solve(covers_cost(price), price)

# Charging $6 loses money on some parcels; $7 covers them all.
[covers_cost(6), covers_cost(7)]`,
    summary: "A fictional delivery contract costs $3 + $2/kg, for parcels up to 2 kg. Find a single price that never falls below that cost: $7 or more. ∀ means every allowed parcel weight. Try changing the 2 kg limit to 3 kg: the minimum becomes $9.",
  },
  {
    group: "Logic", title: "Can a thrown ball reach the shelf?",
    source: `# Throw a ball upward from 1 m at 8 m/s.
# Simplified model: height = 1 + 8*t - 5*t^2 metres, with t in seconds.
# Ignore air resistance. Is there a time after release at the shelf's height?
unknown shelf
height(t) = 1 + 8*t - 5*t^2
reachable(shelf) = shelf >= 0 and (∃t: t >= 0 and height(t) == shelf)
solve(reachable(shelf), shelf)

# A 3 m shelf is reachable; a 5 m shelf is not.
[reachable(3), reachable(5)]`,
    summary: "In this simple vertical-flight model, a ball starts at 1 m with upward speed 8 m/s. ∃ asks whether some time t >= 0 puts it at the shelf. Reachable shelf heights are 0 through 21/5 m (4.2 m), including the peak.",
  },
  {
    group: "Logic", title: "Cut packing foam after measuring",
    source: `# A box is 30 cm wide. Each item is between 20 and 30 cm wide.
# Can we cut 0 to 10 cm of foam to fill the remaining width?
# Measure each item first, then choose the foam: true.
∀width: (width >= 20 and width <= 30) implies (∃foam: foam >= 0 and foam <= 10 and width + foam == 30)

# Cut one foam width in advance that fits EVERY item: false.
∃foam: foam >= 0 and foam <= 10 and (∀width: (width >= 20 and width <= 30) implies width + foam == 30)`,
    summary: "A 30 cm box needs a different foam filler for each item: 10 cm for a 20 cm item, 5 cm for a 25 cm item. ∀width then ∃foam lets you measure first. Reversing them asks for one fixed filler for all widths, which cannot work.",
  },
  {
    group: "Logic", title: "Calibrate a temperature sensor",
    source: `# A simulated sensor reads 2*T + 10 when the temperature is T degrees C.
# Correct it using gain*reading + offset. Which gain permits an exact correction?
unknown gain, offset
possible = ∃offset: let reading(t) = 2*t + 10 in ∀temperature: gain*reading(temperature) + offset == temperature
solve(possible, gain)

# With gain = 1/2, find the offset that works at EVERY temperature.
correct = ∀temperature: (2*temperature + 10)/2 + offset == temperature
solve(correct, offset)

# A raw reading of 70 becomes 30 degrees C.
70/2 - 5`,
    summary: "For this known linear sensor model, recover temperature by halving the reading and subtracting 5. The identity must hold at every temperature, so coefficient matching gives gain = 1/2 and offset = -5. This is exact model correction, not a fit to noisy measurements.",
  },

  { group: "Sets", title: "Venn diagram", source: "a = {1, 2, 3, 4}; b = {3, 4, 5}\nvenn(a, b)\n\n# The union, the shared part, and what only a has\n[union(a, b), intersect(a, b), difference(a, b)]", summary: "venn draws two sets as circles. union, intersect and difference give {1, 2, 3, 4, 5}, {3, 4} and {1, 2}." },
  { group: "Sets", title: "Inequalities", source: "unknown x\nsolve(x^2 < 4)\n\n# The sign changes at -2 and at 1\nsolve((x - 1)/(x + 2) <= 0)\n\n# The distances to 1 and to 0 add up to less than 3\nsolve(abs(x - 1) + abs(x) < 3)", summary: "solve also handles inequalities, and answers with intervals. x² < 4 holds for −2 < x < 2." },
  { group: "Sets", title: "Build sets with a rule", source: "{k^2 for k in -5..5}\n\n# With a condition\n{n for n in 1..50 if is_prime(n)}\n\n# Every part of a set\nsubsets({1, 2, 3})", summary: "A set can come from a rule: {k² for k in −5..5} keeps each square once. An if filters the primes, and subsets lists the 8 subsets of {1, 2, 3}." },

  {
    group: "Topology", title: "Torus or Klein bottle?",
    source: `[euler_characteristic(torus()), euler_characteristic(klein_bottle())]

# Homology tells them apart
homology(torus())

homology(klein_bottle())`,
    summary: "The torus and the Klein bottle both have an Euler characteristic of 0. homology tells them apart: the first homology of the Klein bottle has a Z/2 part, and the torus has none.",
  },
  {
    group: "Topology", title: "Find the loop in noisy points",
    source: `points = []
for k in 1..12
  points = append(points, approx([cos(pi*k/6), sin(pi*k/6)]*(1 + mod(5k, 7)/30), 8))
end
draw(points)

# One loop lives long: the circle
persistence_plot(points)`,
    summary: "The points lie near a circle, with noise. persistence_plot grows a disk around each point: the circle shows as the one loop that lives long.",
  },
  { group: "Topology", title: "Tell knots apart", source: "unknown t\nalexander(\"trefoil\", t)\n\n# Another polynomial, so another knot\nalexander(\"figure eight\", t)", summary: "alexander computes a polynomial that stays the same when a knot moves. The trefoil and the figure eight have different polynomials, so they are different knots." },

  {
    group: "Graphs", title: "Petersen graph and a spanning tree",
    source: `g = petersen_graph()
highlight(g, spanning_tree(g))

# How many colors it needs, and the ways to color it with 3
unknown k
[max(coloring(g)), chromatic_polynomial(g, 3)]`,
    summary: "spanning_tree picks edges that reach every vertex with no cycle. coloring gives each vertex a color different from its neighbors: the Petersen graph needs 3 colors. chromatic_polynomial counts 120 ways to color the graph with 3 colors.",
  },
  {
    group: "Graphs", title: "The bridges of Königsberg",
    source: `# A walk over every bridge once needs 0 or 2 odd degrees
bridges = graph([[1, 2], [1, 2], [1, 3], [1, 3], [1, 4], [2, 4], [3, 4]])
bridges

# All four are odd
degrees(bridges)

# So no walk exists
euler_path(bridges)`,
    summary: "A walk over every bridge once needs 0 or 2 land masses with an odd number of bridges. degrees shows that all four are odd, so euler_path finds no walk.",
  },
  {
    group: "Graphs", title: "A* against Dijkstra",
    source: `# Drag S, G or any corner. The amber circle is mud: 5 per cell
field = grid_map(20, 10, [2, 6], [18, 5],
  wall([5, 4], [5, 9], [8, 9]),
  polygon([12, 2], [15, 3], [14, 8], [11, 7]),
  slow(circle([8, 3], 2), 5))
explore(field, "a*", "dijkstra")`,
    summary: "explore runs two path searches on the same map. Dijkstra visits cells in every direction, and A* aims at the goal, so A* visits fewer cells for a path of the same cost.",
  },
  {
    group: "Graphs", title: "Five ways through a maze",
    source: `# Run it again for another maze
explore(random_map(18, 12, 1/4), "a*", "dijkstra", "greedy", "breadth", "depth")`,
    summary: "random_map draws a maze, and explore compares five searches. Breadth-first finds the shortest path; depth-first and greedy find a path faster, but often a longer one.",
  },
];

export const FINANCE_SAMPLES: Sample[] = [
  {
    group: "Finance", title: "Call spread estimator",
    source: `price = slider(100, 60, 140, 0.5)
days = slider(90, 0, 365)
volatility = slider(25, 5, 100)
buy = slider(100, 60, 140)
sell = slider(110, 60, 140)
paid = slider(3.5, 0, 20, 0.05)
spread = call_option(buy) - call_option(sell)
now = market(price, days/365, 4/100, volatility/100)
option_plot(spread, now, paid)

# What it is worth now, and the share price where it breaks even
["worth now", approx(option_price(spread, now), 5)]

["breakeven", approx(breakevens(spread, paid), 6)]`,
    summary: "A call spread buys a call at one strike and sells one at a higher strike. option_plot shows the profit at each price of the share, now and at expiry. The sliders change the market and the strikes.",
  },
  {
    group: "Finance", title: "What an option reacts to",
    source: `now = market(100, 30/365, 4/100, 30/100)
straddle = call_option(100) + put_option(100)
option_plot(straddle, now)

# How the price reacts to the share, time, volatility and rates
greeks(straddle, now)

# The volatility that explains a price of 5 for the call
implied_volatility(call_option(100), now, 5)`,
    summary: "greeks measures how the price of a straddle changes with the share price, time, volatility and rates. implied_volatility finds the volatility that gives a call a price of 5.",
  },
  {
    group: "Finance", title: "A share, from fundamentals",
    source: `# A made-up company, in millions: replace these with a yearly report
revenue = 1000; debt = 300; cash = 200; share_count = 50
margin = slider(20, 0, 50)
growth = slider(12, 0, 30)
discount = slider(9, 6, 15, 0.5)
tax = 25/100
forever = 2/100
# Each 1 of new yearly sales needs 0.5 of investment
investment = 1/2

# Growth fades to 2% over 10 years. Free cash = profit after tax - investment
function value_share(first_growth, wanted)
  sales = revenue
  total = 0
  for year in 1..10
    rate = first_growth + (forever - first_growth)*(year - 1)/9
    free = sales*(1 + rate)*margin/100*(1 - tax) - sales*rate*investment
    sales = sales*(1 + rate)
    total = total + free/(1 + wanted)^year
  end
  later = sales*(1 + forever)*margin/100*(1 - tax) - sales*forever*investment
  total = total + later/(wanted - forever)/(1 + wanted)^10
  return (total - debt + cash)/share_count
end

["worth per share", approx(value_share(growth/100, discount/100), 4)]

unknown d
# The same company, for each return that you ask for (d, in %)
plot(value_share(growth/100, d/100), 6, 15)`,
    summary: "value_share adds up 10 years of free cash, then a value for the years after, each discounted to today. The plot shows the value of one share for each return that you ask for.",
  },
];
