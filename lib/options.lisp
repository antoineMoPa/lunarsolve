; Options on a stock, with the formula of Black, Scholes and Merton.
;
;   spread = call_option(100) - call_option(110)      a position is a sum: + buys, - sells
;   now = market(100, 1/4, 4/100, 25/100)             price, years left, rate, volatility
;   option_price(spread, now)                         also greeks, option_plot, breakevens...
;
; Every leg of a position expires at the same time.

(load "finance.lisp")

; ---- Positions ----

(define expect-strike
  (function (name strike)
    (expect-formula strike)
    (if (and (is-number strike) (<= strike 0)) (fail name "needs a strike above 0, got" (format-math strike)))
    strike))

(document 'call_option "Options" "call_option(strike)" "The right to buy a share at strike. Add options up to build a position: + buys, - sells."
  '(("strike" "the price in the contract"))
  "spread = call_option(100) - call_option(110); payoff(spread, 107)")

(define math:call_option (function (strike) (list 'call_option (expect-strike "call_option" strike))))

(document 'put_option "Options" "put_option(strike)" "The right to sell a share at strike. Add options up to build a position: + buys, - sells."
  '(("strike" "the price in the contract"))
  "straddle = call_option(100) + put_option(100); payoff(straddle, 80)")

(define math:put_option (function (strike) (list 'put_option (expect-strike "put_option" strike))))

(document 'shares "Options" "shares(count)" "Shares of the stock itself, to mix with options. shares(1) - call_option(110) is a covered call."
  '(("count" "how many. Below 0 sells them"))
  "payoff(shares(1) - call_option(110), 130)")

(define math:shares (function (count) (multiply (expect-formula count) (list 'shares 1))))

(define is-option-leg
  (function (value) (or (is-call-to 'call_option value) (is-call-to 'put_option value) (is-call-to 'shares value))))

; ((leg count)...)
(define list-position-legs
  (function (name position)
    (define expanded (if (is-formula position) (math:expand position) nothing))
    (define legs (map-items split-term (if (is-call-to '+ expanded) (rest expanded) (list expanded))))
    (map-items
      (function (leg)
        (if (not (is-option-leg (first leg)))
            (fail name "needs options, like call_option(100) - call_option(110), got" (format-math position))))
      legs)
    legs))

; The sum of count * value over the legs.
(define add-legs
  (function (legs find-value)
    (fold-items (function (total leg) (add total (multiply (get-second leg) (find-value (first leg))))) 0 legs)))

; ---- The market ----

(document 'market "Options" "market(price, years, rate, volatility, dividend)" "What the value of an option depends on, besides its strike."
  '(("price" "the price of the stock now")
    ("years" "the time left, like 30/365. At 0 the options expire")
    ("rate" "the yearly interest rate, like 4/100")
    ("volatility" "how much the stock moves in a year, like 25/100")
    ("dividend" "the yearly dividend, as a part of the price. Optional: 0"))
  "approx(option_price(call_option(100), market(100, 1/4, 4/100, 25/100)), 6)")

(define math:market
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 4) (> count 5)) (fail "write market(price, years, rate, volatility), then the dividend if there is one"))
    (map-items expect-formula arguments)
    (define expect-at-least
      (function (meaning value is-right)
        (if (is-number value) (if (not (is-right value)) (fail "market got a" meaning "of" (format-math value))))))
    (expect-at-least "price" (first arguments) (function (value) (> value 0)))
    (expect-at-least "time left" (get-second arguments) (function (value) (>= value 0)))
    (expect-at-least "volatility" (get-item-at arguments 3) (function (value) (> value 0)))
    (prepend 'market (if (= count 5) arguments (join-lists arguments '(0))))))

(define expect-market
  (function (name value)
    (if (not (is-call-to 'market value))
        (fail name "needs a market, like market(100, 1/4, 4/100, 25/100), got" (format-math value)))
    value))

(define get-market-price (function (market) (get-item-at market 1)))
(define get-market-years (function (market) (get-item-at market 2)))
(define get-market-rate (function (market) (get-item-at market 3)))
(define get-market-volatility (function (market) (get-item-at market 4)))
(define get-market-dividend (function (market) (get-item-at market 5)))

(define replace-market-item
  (function (market position value)
    (if (= position 0) (prepend value (rest market))
        (prepend (first market) (replace-market-item (rest market) (- position 1) value)))))

; For results that are decimals.
(define expect-decimal-market
  (function (name market)
    (prepend 'market
      (map-items
        (function (value)
          (define number (approximate-formula value 17))
          (if (not (is-number number)) (fail name "needs numbers in the market, got" (format-math value)))
          number)
        (rest (expect-market name market))))))

(define expect-decimal-amount
  (function (name amount)
    (define number (if (is-formula amount) (approximate-formula amount 17) nothing))
    (if (not (is-number number)) (fail name "needs a number for what you paid, got" (format-math amount)))
    number))

(define check-number-strikes
  (function (name legs)
    (map-items
      (function (leg) (if (not (is-number (get-second (first leg)))) (fail name "needs numbers as strikes")))
      legs)))

; ---- Value ----

(define build-normal-share (function (z) (math:cumulative (math:normal 0 1) z)))

(define find-leg-payoff
  (function (leg price)
    (define strike (get-second leg))
    (if (is-call-to 'shares leg) price
    (if (is-call-to 'call_option leg) (math:relu (subtract price strike))
        (math:relu (subtract strike price))))))

(define price-leg
  (function (leg market)
    (define price (get-market-price market))
    (define years (get-market-years market))
    (define kept (math:exp (multiply -1 (multiply (get-market-dividend market) years))))
    (if (is-call-to 'shares leg) (return price))
    (if (= years 0) (return (find-leg-payoff leg price)))
    (define strike (get-second leg))
    (define discounted (multiply strike (math:exp (multiply -1 (multiply (get-market-rate market) years)))))
    (define spread (multiply (get-market-volatility market) (math:sqrt years)))
    (define drift (multiply (subtract (get-market-rate market) (get-market-dividend market)) years))
    (define upper (add (divide (add (math:ln (divide price strike)) drift) spread) (divide spread 2)))
    (define lower (subtract upper spread))
    (if (is-call-to 'call_option leg)
        (subtract (multiply (multiply price kept) (build-normal-share upper)) (multiply discounted (build-normal-share lower)))
        (subtract (multiply discounted (build-normal-share (multiply -1 lower)))
                  (multiply (multiply price kept) (build-normal-share (multiply -1 upper)))))))

(define price-legs
  (function (legs market) (add-legs legs (function (leg) (price-leg leg market)))))

(define find-legs-payoff
  (function (legs price) (add-legs legs (function (leg) (find-leg-payoff leg price)))))

(document 'option_price "Options" "option_price(position, market)" "The fair price, when options are only used on the last day (Black-Scholes). With unknowns in the market it is a formula, to plot or derive."
  '(("position" "like call_option(100) - call_option(110)")
    ("market" "market(price, years, rate, volatility)"))
  "approx(option_price(call_option(100) - call_option(110), market(100, 1/4, 4/100, 25/100)), 6)")

(define math:option_price
  (function (position market)
    (price-legs (list-position-legs "option_price" position) (expect-market "option_price" market))))

(document 'payoff "Options" "payoff(position, price)" "What the position is worth on the last day, if the stock ends at price."
  '(("position" "like call_option(100) - call_option(110)")
    ("price" "a number, or an unknown to plot it"))
  "unknown s; payoff(call_option(100) - call_option(110), s)")

(define math:payoff
  (function (position price) (find-legs-payoff (list-position-legs "payoff" position) (expect-formula price))))

(document 'greeks "Options" "greeks(position, market)" "How the value moves: delta and gamma per dollar of the stock, theta per day that passes, vega and rho per point (1%) of volatility and rate."
  '(("position" "like call_option(100) - call_option(110)")
    ("market" "market(price, years, rate, volatility)"))
  "greeks(call_option(100), market(100, 1/4, 4/100, 25/100))")

(define math:greeks
  (function (position market)
    (define legs (list-position-legs "greeks" position))
    (define numbers (expect-decimal-market "greeks" market))
    (check-number-strikes "greeks" legs)
    (if (= (get-market-years numbers) 0) (fail "greeks needs some time left"))
    (define names (map-items math:make_hidden_unknown '("price" "years" "rate" "volatility")))
    (define formula (price-legs legs (prepend 'market (join-lists names (list (get-market-dividend numbers))))))
    (define measure
      (function (slope)
        (combine-items (function (name value) (set slope (math:replace slope name value))) names (take-items 4 (rest numbers)))
        (approximate-formula slope 15)))
    (define derive-by (function (formula position) (math:derive formula (get-item-at names position))))
    (define delta (derive-by formula 0))
    (define build-row
      (function (name value) (list '== name (approximate-formula value 6))))
    (build-list
      (list
        (build-row 'delta (measure delta))
        (build-row 'gamma (measure (derive-by delta 0)))
        (build-row 'theta (/ (measure (derive-by formula 1)) -365))
        (build-row 'vega (/ (measure (derive-by formula 3)) 100))
        (build-row 'rho (/ (measure (derive-by formula 2)) 100))))))

(document 'implied_volatility "Options" "implied_volatility(position, market, paid)" "The volatility that explains a price. A spread can have two: then it gives a list."
  '(("position" "like call_option(100)")
    ("market" "its volatility does not matter")
    ("paid" "the price of the position on the market"))
  "implied_volatility(call_option(100), market(100, 1/4, 4/100, 25/100), 5)")

(define math:implied_volatility
  (function (position market paid)
    (define legs (list-position-legs "implied_volatility" position))
    (check-number-strikes "implied_volatility" legs)
    (define numbers (expect-decimal-market "implied_volatility" market))
    (if (= (get-market-years numbers) 0) (fail "implied_volatility needs some time left"))
    (define volatility (math:make_hidden_unknown "volatility"))
    (define found
      (find-sign-changes
        (subtract (price-legs legs (replace-market-item numbers 4 volatility)) (expect-decimal-amount "implied_volatility" paid))
        volatility 1/1000 5))
    (if (is-empty found) (fail "no volatility from 0.1% to 500% gives this price"))
    (if (is-empty (rest found)) (first found) (build-list found))))

; ---- Early exercise ----

(define tree-steps 500)

; The binomial tree of Cox, Ross and Rubinstein. prices go from the lowest to the highest.
(define price-leg-with-tree
  (function (leg market steps)
    ; Without a dividend, a call is worth more kept than used.
    (define is-kept-call
      (and (is-call-to 'call_option leg) (= (get-market-dividend market) 0) (>= (get-market-rate market) 0)))
    (if (or is-kept-call (is-call-to 'shares leg) (= (get-market-years market) 0)) (return (price-leg leg market)))
    (define decimal (function (formula) (approximate-formula formula 17)))
    (define step (/ (get-market-years market) steps))
    (define up (decimal (math:exp (multiply (get-market-volatility market) (math:sqrt step)))))
    (define down (decimal (/ 1 up)))
    (define growth
      (decimal (math:exp (* step (- (get-market-rate market) (get-market-dividend market))))))
    (define chance (decimal (/ (- growth down) (- up down))))
    (if (or (< chance 0) (> chance 1)) (fail "american_price needs a higher volatility for this rate"))
    (define discount (math:exp (* -1 step (get-market-rate market))))
    (define up-weight (decimal (multiply discount chance)))
    (define down-weight (decimal (multiply discount (- 1 chance))))
    (define sign (if (is-call-to 'call_option leg) 1 -1))
    (define strike (decimal (get-second leg)))
    (define exercise (function (prices) (floats-multiply sign (floats-subtract prices strike))))
    (define pick-larger (function (a b) (floats-map '(* 1/2 (+ a b (abs (+ a (* -1 b))))) '(a b) a b)))
    (define prices
      (floats-multiply (decimal (get-market-price market))
        (floats-map (list 'exp (list '* (decimal (math:ln up)) 'i)) '(i) (floats-range (- steps) 2 (+ steps 1)))))
    (define values (pick-larger (exercise prices) (build-zero-floats (+ steps 1))))
    (define count steps)
    (while (> count 0)
      (set prices (floats-multiply up (floats-slice prices 0 count)))
      (set values
        (pick-larger (exercise prices)
          (floats-add (floats-multiply up-weight (floats-slice values 1 (+ count 1)))
                      (floats-multiply down-weight (floats-slice values 0 count)))))
      (set count (- count 1)))
    (floats-get-decimal values 0 12)))

(document 'american_price "Options" "american_price(position, market)" "The price when options can be used on any day, like most options on US stocks. A binomial tree of 500 steps: good to about a cent."
  '(("position" "like put_option(100). Each leg is used at its own best time")
    ("market" "market(price, years, rate, volatility)"))
  "american_price(put_option(110), market(100, 1, 5/100, 25/100))")

; The mean of two trees, because odd and even trees err on opposite sides.
(define math:american_price
  (function (position market)
    (define legs (list-position-legs "american_price" position))
    (check-number-strikes "american_price" legs)
    (define numbers (expect-decimal-market "american_price" market))
    (approximate-formula
      (add-legs legs
        (function (leg)
          (divide (add (price-leg-with-tree leg numbers tree-steps) (price-leg-with-tree leg numbers (+ tree-steps 1))) 2)))
      6)))

; ---- Profit on the last day ----

; Between two strikes the payoff is a line. Returns the prices where it is worth paid, in order.
(define list-breakevens
  (function (legs paid)
    (define strikes (map-items (function (leg) (get-second (first leg)))
                               (keep-items (function (leg) (not (is-call-to 'shares (first leg)))) legs)))
    (define knots (remove-repeated-numbers (sort-items < (prepend 0 strikes))))
    (define measure (function (price) (subtract (find-legs-payoff legs price) paid)))
    (define found '())
    (define low (first knots))
    (map-items
      (function (high)
        (define before (measure low))
        (define after (measure high))
        (if (= before 0) (set found (prepend low found)))
        (if (< (* before after) 0)
            (set found (prepend (- low (/ (* before (- high low)) (- after before))) found)))
        (set low high))
      (rest knots))
    (define last (measure low))
    (define slope (- (measure (+ low 1)) last))
    (if (= last 0) (set found (prepend low found))
    (if (< (* last slope) 0) (set found (prepend (- low (/ last slope)) found))))
    (reverse-items found)))

(define remove-repeated-numbers
  (function (sorted)
    (reverse-items
      (fold-items
        (function (kept number) (if (is-empty kept) (list number) (if (= (first kept) number) kept (prepend number kept))))
        '() sorted))))

(document 'breakevens "Options" "breakevens(position, paid)" "The prices of the stock, on the last day, where you neither win nor lose."
  '(("position" "like call_option(100) - call_option(110)")
    ("paid" "what the position cost. Below 0 when you received money"))
  "breakevens(call_option(100) + put_option(100), 8)")

(define math:breakevens
  (function (position paid)
    (define legs (list-position-legs "breakevens" position))
    (check-number-strikes "breakevens" legs)
    (if (not (is-number paid)) (set paid (expect-decimal-amount "breakevens" paid)))
    (build-list (list-breakevens legs paid))))

; ---- Picture ----

(document 'option_plot "Options" "option_plot(position, market, paid)" "The profit for each price of the stock: today, halfway, and on the last day."
  '(("position" "like call_option(100) - call_option(110)")
    ("market" "market(price, years, rate, volatility)")
    ("paid" "what the position cost. Optional: its fair price"))
  "option_plot(call_option(100) - call_option(110), market(100, 1/4, 4/100, 25/100))")

(define math:option_plot
  (function (arguments)
    (if (or (< (count-items arguments) 2) (> (count-items arguments) 3))
        (fail "write option_plot(position, market) or option_plot(position, market, paid)"))
    (define legs (list-position-legs "option_plot" (first arguments)))
    (check-number-strikes "option_plot" legs)
    (define market (expect-decimal-market "option_plot" (get-second arguments)))
    (define paid
      (if (= (count-items arguments) 3) (expect-decimal-amount "option_plot" (get-third arguments))
          (approximate-formula (price-legs legs market) 15)))
    (define price 'price)
    (define years (get-market-years market))
    (define build-profit
      (function (left) (subtract (price-legs legs (prepend 'market (prepend price (prepend left (drop-items 3 market))))) paid)))
    (define ends
      (prepend (get-market-price market)
        (map-items (function (leg) (get-second (first leg)))
          (keep-items (function (leg) (not (is-call-to 'shares (first leg)))) legs))))
    (define low (fold-items pick-lower (first ends) ends))
    (define high (fold-items (function (a b) (if (> a b) a b)) (first ends) ends))
    (define margin
      (+ (/ (- high low) 2) (* 3/2 (get-market-price market) (approximate-formula (multiply (get-market-volatility market) (math:sqrt years)) 15))
         (/ high 50)))
    (define curves (if (= years 0) (list (build-profit 0)) (list (build-profit years) (build-profit (/ years 2)) (build-profit 0))))
    (define labels (if (= years 0) '("on the last day") '("today" "halfway" "on the last day")))
    (define bottom (if (> (- low margin) 0) (- low margin) (/ low 100)))
    (relabel-plot (math:plot (join-lists curves (list price (round-plot-end bottom) (round-plot-end (+ high margin))))) labels)))

(define round-plot-end (function (value) (approximate-formula value 3)))

; The legend shows these texts instead of the formulas.
(define relabel-plot
  (function (plot labels)
    (define write (function (item label) (prepend label (prepend (format-latex-text label) (rest (rest item))))))
    (join-lists (take-items 4 plot)
      (prepend (combine-items write (get-item-at plot 4) labels) (drop-items 5 plot)))))
