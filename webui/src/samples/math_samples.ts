// Samples of logic, sets, topology, graphs and exact calculus.

import type { Sample } from "./sample_list.ts";

export const CALCULUS_SAMPLES: Sample[] = [
  { group: "Calculus", title: "Limits", source: "unknown x\nlimit(sin(x)/x, x, 0)\nlimit((1 + 1/x)^x, x, infinity)\nlimit(sqrt(x^2 + x) - x, x, infinity)" },
  { group: "Calculus", title: "Area under the bell curve", source: "unknown x\nplot(exp(-x^2), -3, 3)\nintegrate(exp(-x^2), x, -infinity, infinity)" },
  { group: "Calculus", title: "Sums with a closed form", source: "unknown k, n\nsum(k^2, k, 1, n)\nsum(1/k^2, k, 1, infinity)\nsum(1/(k*(k + 1)), k, 1, n)" },
  { group: "Calculus", title: "Gradient, curl and laplacian", source: "unknown x, y, z\ngradient(x^2*y*z, [x, y, z])\ncurl([-y, x, 0], [x, y, z])\nlaplacian(ln(x^2 + y^2), [x, y])" },
  { group: "Calculus", title: "The largest box from a sheet", source: "# Cut squares of side x from the corners of a 10 by 16 sheet, then fold\nunknown x\nvolume = x*(10 - 2x)*(16 - 2x)\nplot(volume, 0, 5)\nmaximize(volume, x, interval(0, 5))" },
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
plot_points([[k, length([r for r in rolls if r == k])] for k in 0..20])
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
];
