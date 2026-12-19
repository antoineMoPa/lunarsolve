// Samples of logic, sets, topology, graphs and exact calculus.

import type { Sample } from "./sample_list.ts";

export const CALCULUS_SAMPLES: Sample[] = [
  { group: "Calculus", title: "Limits", source: "unknown x\nlimit(sin(x)/x, x, 0)\nlimit((1 + 1/x)^x, x, infinity)\nlimit(sqrt(x^2 + x) - x, x, infinity)" },
  { group: "Calculus", title: "Area under the bell curve", source: "unknown x\nplot(exp(-x^2), -3, 3)\nintegrate(exp(-x^2), x, -infinity, infinity)" },
  { group: "Calculus", title: "Sums with a closed form", source: "unknown k, n\nsum(k^2, k, 1, n)\nsum(1/k^2, k, 1, infinity)\nsum(1/(k*(k + 1)), k, 1, n)" },
  { group: "Calculus", title: "Gradient, curl and laplacian", source: "unknown x, y, z\ngradient(x^2*y*z, [x, y, z])\ncurl([-y, x, 0], [x, y, z])\nlaplacian(ln(x^2 + y^2), [x, y])" },
  { group: "Calculus", title: "The largest box from a sheet", source: "# Cut squares of side x from the corners of a 10 by 16 sheet, then fold\nunknown x\nvolume = x*(10 - 2x)*(16 - 2x)\nplot(volume, 0, 5)\nmaximize(volume, x, interval(0, 5))" },
];

export const HEATMAP_SAMPLES: Sample[] = [
  { group: "Heat maps", title: "A function and its derivatives", source: "unknown x, y\nf = x*exp(-x^2 - y^2)\nheatmap(f, -2, 2)\nheatmap(derive(f, x), -2, 2)\nheatmap(derive(f, y), -2, 2)" },
  { group: "Heat maps", title: "Ripples that move", source: "unknown x, y, t\nheatmap(sin(x^2 + y^2 - t), -4, 4)" },
  { group: "Heat maps", title: "Waves in a box", source: "# Move the cuts with the sliders, or switch to the surface\nunknown x, y, z\nheatmap(sin(x)*cos(y) + sin(y)*cos(z) + sin(z)*cos(x))" },
  { group: "Heat maps", title: "Slope of a surface", source: "unknown x, y, z\nf = x*exp(-x^2 - y^2)\nslope = sqrt(derive(f, x)^2 + derive(f, y)^2)\nheatmap(slope, z == 3*f, -2, 2)" },
  { group: "Spherical harmonics", title: "An f orbital", source: "unknown theta, phi\nY = real_harmonic(3, 2, theta, phi)\nY\nplot_spherical(Y)" },
  { group: "Spherical harmonics", title: "On a ball", source: "unknown theta, phi\nplot_spherical(real_harmonic(5, 3, theta, phi), 1)" },
  { group: "Spherical harmonics", title: "A ball that rings", source: "unknown theta, phi, t\nwave = real_harmonic(4, 2, theta, phi)*cos(t)\nplot_spherical(wave, 1 + wave/2)" },
  { group: "Spherical harmonics", title: "Complex harmonic", source: "unknown theta, phi\nspherical_harmonic(2, 1, theta, phi)" },
  { group: "Spherical harmonics", title: "Electron cloud, 3d orbital", source: "unknown x, y, z\nr = sqrt(x^2 + y^2 + z^2)\npsi = (3*z^2 - r^2)*exp(-r/3)\nheatmap(psi, -15, 15)" },
];

export const STRUCTURE_SAMPLES: Sample[] = [
  {
    group: "Probability", title: "Bell curves",
    source: `unknown x
short = normal(0, 1)
wide = normal(1, 2)
plot(density(short, x), density(wide, x), cumulative(short, x), -6, 6)
approx(probability_between(short, -2, 2))`,
  },
  {
    group: "Probability", title: "Toss 20 coins, 2000 times",
    source: `coins = binomial_distribution(20, 1/2)
rolls = random_sample(coins, 2000)
bar_plot(frequencies(rolls))
bar_plot(coins)
[approx(mean(rolls), 4), expectation(coins)]`,
  },
  {
    group: "Probability", title: "Exact curve and trend through points",
    source: `unknown x
data = [[0, 0], [1, 1], [2, 1], [3, 4], [4, 3], [5, 6]]
plot(interpolate(data, x), linear_fit(data, x), 0, 5)`,
  },

  { group: "Algebra of structures", title: "Factor polynomials", source: "unknown x, y\nfactor(x^4 + 4)\nfactor(x^6 - y^6)\ngcd(x^2 - 1, x^2 - 3x + 2)" },
  { group: "Algebra of structures", title: "Symmetries of a triangle", source: "group = dihedral_group(3)\ngroup\ncayley_table(group)\nis_abelian(group)" },
  { group: "Algebra of structures", title: "The best fractions for pi", source: "terms = continued_fraction(pi, 6)\nterms\nconvergents(terms)" },

  { group: "Logic", title: "Truth table", source: "unknown p, q\ntruth_table([p implies q, not q implies not p])" },
  {
    group: "Logic", title: "Karnaugh map (Quine-McCluskey)",
    source: `unknown a, b, c, d
f = from_minterms([0, 2, 5, 7, 8, 10, 13, 15], [a, b, c, d])
f
karnaugh(f, [a, b, c, d])`,
  },
  { group: "Logic", title: "Simplify and prove", source: "unknown p, q\nsimplify((p or q) and (p or not q))\nprove(((p implies q) and p) implies q)\nfind_example(not (p implies q))" },
  {
    group: "Logic", title: "For all, there exists",
    source: `# Euler's formula gives primes, until it does not
for_all(n in 0..100, is_prime(n^2 + n + 41))
unknown x
for_all(x, x^2 >= 0)
there_exists(x, x^2 == 2)`,
  },

  { group: "Sets", title: "Venn diagram", source: "a = {1, 2, 3, 4}; b = {3, 4, 5}\nvenn(a, b)\n[union(a, b), intersect(a, b), difference(a, b)]" },
  { group: "Sets", title: "Inequalities", source: "unknown x\nsolve(x^2 < 4)\nsolve((x - 1)/(x + 2) <= 0)\nsolve(abs(x - 1) + abs(x) < 3)" },
  { group: "Sets", title: "Build sets with a rule", source: "{k^2 for k in -5..5}\n{n for n in 1..50 if is_prime(n)}\nsubsets({1, 2, 3})" },

  {
    group: "Topology", title: "Torus or Klein bottle?",
    source: `[euler_characteristic(torus()), euler_characteristic(klein_bottle())]
homology(torus())
homology(klein_bottle())`,
  },
  {
    group: "Topology", title: "Find the loop in noisy points",
    source: `points = []
for k in 1..12
  points = append(points, approx([cos(pi*k/6), sin(pi*k/6)]*(1 + mod(5k, 7)/30), 8))
end
draw(points)
persistence_plot(points)`,
  },
  { group: "Topology", title: "Tell knots apart", source: "unknown t\nalexander(\"trefoil\", t)\nalexander(\"figure eight\", t)" },

  {
    group: "Graphs", title: "Petersen graph and a spanning tree",
    source: `g = petersen_graph()
highlight(g, spanning_tree(g))
unknown k
[max(coloring(g)), chromatic_polynomial(g, 3)]`,
  },
  {
    group: "Graphs", title: "The bridges of Königsberg",
    source: `# A walk over every bridge once needs 0 or 2 odd degrees
bridges = graph([[1, 2], [1, 2], [1, 3], [1, 3], [1, 4], [2, 4], [3, 4]])
bridges
degrees(bridges)
euler_path(bridges)`,
  },
  {
    group: "Graphs", title: "A* against Dijkstra",
    source: `# Drag S, G or any corner. The amber circle is mud: 5 per cell
field = grid_map(20, 10, [2, 6], [18, 5],
  wall([5, 4], [5, 9], [8, 9]),
  polygon([12, 2], [15, 3], [14, 8], [11, 7]),
  slow(circle([8, 3], 2), 5))
explore(field, "a*", "dijkstra")`,
  },
  {
    group: "Graphs", title: "Five ways through a maze",
    source: `# Run it again for another maze
explore(random_map(18, 12, 1/4), "a*", "dijkstra", "greedy", "breadth", "depth")`,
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
["worth now", approx(option_price(spread, now), 5)]
["breakeven", approx(breakevens(spread, paid), 6)]`,
  },
  {
    group: "Finance", title: "What an option reacts to",
    source: `now = market(100, 30/365, 4/100, 30/100)
straddle = call_option(100) + put_option(100)
greeks(straddle, now)
option_plot(straddle, now)
# The volatility that explains a price of 5 for the call
implied_volatility(call_option(100), now, 5)`,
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
  },
];
