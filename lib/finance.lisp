; The value of money over time, and of stocks.

(load "distributions.lisp")

; ---- Zeros on a grid ----

(define zero-grid-size 1000)

; The decimals between low and high where a formula of one unknown changes its sign.
(define find-sign-changes
  (function (formula name low high)
    (define found '())
    (define positions (build-even-floats low high))
    (define values (floats-map formula (list name) positions))
    (define signs (get-list-items (floats-to-list (multiply-neighbors values))))
    (define index 0)
    (while (not (is-empty signs))
      (if (or (< (first signs) 0) (and (= (first signs) 0) (= (floats-get values index) 0)))
          (set found
            (prepend (refine-sign-change formula name (floats-get-decimal positions index 17)
                                         (floats-get-decimal positions (+ index 1) 17))
                     found)))
      (set signs (rest signs))
      (set index (+ index 1)))
    (reverse-items found)))

(define build-even-floats
  (function (low high) (floats-range low (approximate-formula (/ (- high low) zero-grid-size) 17) (+ zero-grid-size 1))))

(define multiply-neighbors
  (function (values)
    (floats-multiply (floats-slice values 0 zero-grid-size) (floats-slice values 1 (+ zero-grid-size 1)))))

(define refine-sign-change
  (function (formula name low high)
    (define round 0)
    (while (< round 4)
      (define positions (build-even-floats low high))
      (define index (floats-min-position (multiply-neighbors (floats-map formula (list name) positions))))
      (set low (floats-get-decimal positions index 17))
      (set high (floats-get-decimal positions (+ index 1) 17))
      (set round (+ round 1)))
    (approximate-formula (/ (+ low high) 2) 10)))

; ---- Cash flows ----

(define expect-cash-flows
  (function (name flows)
    (if (not (and (is-math-list flows) (> (count-items flows) 1)))
        (fail name "needs a list of amounts, like [100, 100, 1100]"))
    (map-items expect-formula (rest flows))))

; flows at the end of year first-year, first-year + 1...
(define discount-cash-flows
  (function (flows rate first-year)
    (define total 0)
    (define year first-year)
    (map-items
      (function (flow)
        (set total (add total (divide flow (raise (add 1 rate) year))))
        (set year (+ year 1)))
      flows)
    total))

(document 'present_value "Finance" "present_value(amounts, rate)" "What amounts at the end of year 1, 2, 3... are worth today."
  '(("amounts" "a list, one amount per year")
    ("rate" "the yearly rate, like 5/100"))
  "present_value([100, 100, 1100], 5/100)")

(define math:present_value
  (function (amounts rate) (discount-cash-flows (expect-cash-flows "present_value" amounts) (expect-formula rate) 1)))

(document 'internal_rate "Finance" "internal_rate(amounts)" "The yearly rate an investment earns. The first amount is today, the others follow year by year."
  '(("amounts" "a list. What you pay is negative"))
  "internal_rate([-1000, 300, 400, 500])")

(define math:internal_rate
  (function (amounts)
    (define flows (expect-cash-flows "internal_rate" amounts))
    (if (has-item (function (flow) (not (is-number flow))) flows) (fail "internal_rate needs numbers"))
    (define rate (math:make_hidden_unknown "rate"))
    (define found (find-sign-changes (discount-cash-flows flows rate 0) rate -9/10 10))
    (if (is-empty found) (fail "internal_rate found no rate between -90% and 1000%. Pay first, like [-1000, 300, 400, 500]"))
    (if (is-empty (rest found)) (first found) (build-list found))))

(document 'loan_payment "Finance" "loan_payment(amount, rate, periods)" "The equal payment, at the end of each period, that pays back a loan."
  '(("amount" "what you borrow")
    ("rate" "the rate per period: a yearly rate of 6% is 6/100/12 per month")
    ("periods" "how many payments"))
  "approx(loan_payment(300000, 5/100/12, 300), 8)")

(define math:loan_payment
  (function (amount rate periods)
    (if (= rate 0) (return (divide amount periods)))
    (divide (multiply amount rate) (subtract 1 (raise (add 1 rate) (multiply -1 periods))))))

(document 'stock_value "Finance" "stock_value(cash, growth, years, discount, forever)" "The discounted sum (DCF) of a cash flow per share that you already know. The sample \"A share, from fundamentals\" starts from sales, margin and debt."
  '(("cash" "the free cash flow per share of the last year")
    ("growth" "its yearly growth at first, like 10/100")
    ("years" "how many years that growth lasts")
    ("discount" "the yearly return you ask for, like 9/100")
    ("forever" "the growth of all the years after, below discount, like 2/100"))
  "approx(stock_value(5, 10/100, 10, 9/100, 2/100), 6)")

(define math:stock_value
  (function (cash growth years discount forever)
    (if (not (and (is-integer years) (>= years 0) (<= years 200))) (fail "stock_value needs a whole number of years, up to 200"))
    (if (and (are-numbers discount forever) (>= forever discount))
        (fail "stock_value needs a growth forever below the discount: the sum has no end otherwise"))
    (define total 0)
    (define flow cash)
    (define year 1)
    (while (<= year years)
      (set flow (multiply flow (add 1 growth)))
      (set total (add total (divide flow (raise (add 1 discount) year))))
      (set year (+ year 1)))
    (add total
      (divide (multiply flow (add 1 forever))
              (multiply (subtract discount forever) (raise (add 1 discount) years))))))
