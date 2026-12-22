// Samples about measured numbers: formulas with a floor and a cap, distributions, fits, regression and projections.

import type { Sample } from "./sample_list.ts";

export const DATA_SAMPLES: Sample[] = [
  {
    group: "Data", title: "A formula with a floor and a cap",
    source: `# Nothing below 500, then all of x above it, up to 1500
unknown x
paid = min(max(x - 500, 0), 1500)
plot(paid, 0, 3000)

# Its exact average, when x is exponential with a mean of 1000
integrate(paid*density(exponential(1/1000), x), x, 0, infinity)

# The x that gives 1000
solve(paid == 1000)`,
    summary: "min and max work on unknowns, so a rule with a floor and a cap is a formula. You can plot it, integrate it against a density for its exact average, and solve it backwards.",
  },
  {
    group: "Data", title: "Which distribution fits?",
    source: `times = [12, 31, 8, 45, 22, 160, 19, 27, 74, 15, 38, 9, 52, 24, 97, 18, 33, 14, 61, 28]
histogram(times)

# The best of each kind, and how well it explains the data: higher is better
kinds = [normal, exponential, gamma_distribution, lognormal]
fits = [fit_distribution(times, kind) for kind in kinds]
[[fit, log_likelihood(fit, times)] for fit in fits]

# The lognormal wins. The time that 95% stay below
approx(quantile(fits[4], 95/100), 4)

unknown x
plot([density(fits[1], x), density(fits[4], x)], 0, 180)`,
    summary: "fit_distribution finds the parameters that explain the data best, for each kind of distribution. log_likelihood compares the kinds: the lognormal follows the long tail that the normal misses.",
  },
  {
    group: "Data", title: "A total of random parts",
    source: `# About 4 events a year. Most are small, and a few are huge
years = random_totals(poisson(4), pareto(5/2, 1000), 20000)
histogram([min(total, 40000) for total in years], 40)

# An average year, in theory and in the simulation
[approx(expectation(poisson(4))*expectation(pareto(5/2, 1000)), 5), approx(mean(years), 5)]

# A year out of 200 goes above the first number. The second is the average of such years
[approx(quantile(years, 199/200), 4), approx(tail_mean(years, 199/200), 4)]`,
    summary: "random_totals draws how many events happen, then a size for each, and adds them up. The histogram shows 20,000 simulated years. quantile and tail_mean describe the worst ones.",
  },
  {
    group: "Data", title: "Complete a triangle",
    source: `# Sales of 5 products since launch, year after year. Newer ones have shorter rows
sales = [[100, 180, 220, 235, 240], [110, 205, 250, 268], [95, 170, 212], [130, 241], [120]]

# How much a product grows from each year to the next
approx(growth_factors(sales), 4)

# Every row up to year 5, if they keep growing like that
approx(complete_rows(sales), 4)

# The error to expect on each final total, and on their sum
approx(projection_errors(sales), 3)`,
    summary: "Each row grows over time, and newer rows are shorter. complete_rows projects them with the growth of the older rows (the chain ladder method), and projection_errors gives the error to expect.",
  },
  {
    group: "Data", title: "Predict a count from two numbers",
    source: `# Hour of the day, 1 for a weekend, and how many visitors came
table = [["hour", "weekend", "visitors"], [9, 0, 12], [12, 0, 19], [15, 0, 33], [18, 0, 50], [9, 1, 21], [12, 1, 40], [15, 1, 61], [18, 1, 104]]
rows = [[row[1], row[2]] for row in table[2..9]]
visitors = column(table, "visitors")

unknown hour, weekend
model(hour, weekend) = regression(rows, visitors, [hour, weekend], "poisson")
model(hour, weekend)

# A weekend multiplies the visitors by
approx(exp(derive(ln(model(hour, weekend)), weekend)), 3)

plot([model(hour, 0), model(hour, 1)], 8, 20)`,
    summary: "regression finds the formula that predicts a number from several others. With \"poisson\", made for counts, each factor multiplies the result. The answer is a formula, so you can plot it and derive it.",
  },
  {
    group: "Data", title: "How long things last",
    source: `# The share of batteries that fail in each year of use
failing = [2/100, 3/100, 5/100, 9/100, 16/100, 28/100, 45/100, 70/100, 1]
working = cumprod([1 - share for share in failing])
bar_plot(approx(working, 3))

# Half a battery-year in the first year, then what still works
approx(1/2 + sum(working), 3)

# 100 a year for each battery that still works, at 4% a year: its worth today
approx(present_value(100*working, 4/100), 5)`,
    summary: "cumprod turns the share that fails each year into the share that still works. Its sum gives the average life, and present_value turns payments that depend on it into one amount today.",
  },
  {
    group: "Data", title: "Fit any formula to points",
    source: `# A cup of coffee cools: minutes and degrees
points = [[0, 90], [5, 74], [10, 62.5], [20, 46], [30, 36.5], [45, 28.5], [60, 25]]

# The room, the start above it, and the speed
unknown room, start, speed, minutes
cup(minutes, room, start, speed) = room + start*exp(-speed*minutes)
distance = sum([(cup(p[1], room, start, speed) - p[2])^2 for p in points])

best = find_minimum(distance, [room, start, speed], [20, 60, 0.05])
best

fitted(minutes) = cup(minutes, best[2][1], best[2][2], best[2][3])
plot(fitted(minutes), 0, 90)`,
    summary: "find_minimum searches the lowest value of a formula of several unknowns. Here the formula is the squared distance to measured points, so the lowest value gives the curve of a cooling cup.",
  },
];
