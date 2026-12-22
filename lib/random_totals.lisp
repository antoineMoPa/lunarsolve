; Sums of a random number of random amounts, and the average of the worst cases.

(load "amount_distributions.lisp")

(define maximum-simulated-amounts 20000000)

(document 'random_totals "Distributions" "random_totals(count, size, n)" "n random totals. Each one draws how many events happen, then a size for each event, and adds the sizes."
  '(("count" "a distribution of whole numbers, like poisson(3)")
    ("size" "the distribution of one amount, like lognormal(7, 1)")
    ("n" "how many totals, from 1 to 100000"))
  "mean(random_totals(poisson(3), exponential(1/100), 1000))")

(define math:random_totals
  (function (count size n)
    (define name "random_totals")
    (expect-distribution name count)
    (expect-distribution name size)
    (if (not (is-discrete-distribution count))
        (fail name "needs a distribution of whole numbers for the count, like poisson(3), got" (format-math count)))
    (if (not (and (is-integer n) (>= n 1) (<= n maximum-sample-size)))
        (fail name "expects 1 to 100000 totals, got" (format-math n)))
    ; Checks before drawing, because the amounts take the memory.
    (define expected (approximate-formula (math:expectation count) 15))
    (if (and (is-number expected) (> (* expected n) maximum-simulated-amounts))
        (fail name "would draw more than 20 million amounts: take fewer totals"))
    (define ends (floats-cumsum (draw-distribution-floats name count n)))
    (define amount-count (floats-get ends (- n 1)))
    (if (= amount-count 0) (return (floats-to-list ends)))
    (define sums (floats-join (floats 0) (floats-cumsum (draw-distribution-floats name size amount-count))))
    (define starts (if (= n 1) (floats 0) (floats-join (floats 0) (floats-slice ends 0 (- n 1)))))
    (floats-to-list (floats-subtract (floats-select sums ends) (floats-select sums starts)))))

(document 'tail_mean "Statistics" "tail_mean(list, p)" "The mean of the items from quantile(list, p) up: how large the worst cases are on average."
  '(("list" "a list of real numbers")
    ("p" "a number from 0 to 1"))
  "tail_mean([1, 2, 3, 4, 5, 6, 7, 8, 9, 100], 8/10)")

(define math:tail_mean
  (function (items p)
    (if (is-distribution items) (fail "tail_mean needs a list. For a distribution, take a random_sample"))
    (define limit (math:quantile items p))
    (find-average (keep-items (function (item) (not (is-item-before "tail_mean" item limit))) (rest items)))))
