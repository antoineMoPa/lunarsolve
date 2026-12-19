; sum(formula, k, a, b) and product(formula, k, a, b): k counts from a to b.
;
; Between numbers, sum adds the terms. Otherwise it looks for F with F(k + 1) - F(k) == formula,
; and the sum is F(b + 1) - F(a). It knows polynomials times r^k, fractions that telescope, and the
; endless sums of 1/k^2, 1/k^4... and x^k/k!.

(load "limits.lisp")

(define maximum-added-terms 10000)

; ---- Polynomials times powers ----

; c*r^(a*k + b) -> (ratio constant), and nothing for other factors.
(define split-ratio
  (function (factor k)
    (define is-exponential (is-call-to 'exp factor))
    (if (not (or is-exponential (is-call-to '^ factor))) (return nothing))
    (define base (if is-exponential 1 (get-second factor)))
    (define exponent (if is-exponential (get-second factor) (get-third factor)))
    (if (or (contains-variable base k) (not (contains-variable exponent k))) (return nothing))
    (define slope (math:simplify (math:derive exponent k)))
    (if (contains-variable slope k) (return nothing))
    (define start (math:replace exponent k 0))
    (define raise-base
      (function (power) (if is-exponential (call-known-function 'exp power) (raise base power))))
    (list (raise-base slope) (raise-base start))))

; Returns ((ratio polynomial)...), or nothing.
(define split-into-ratios
  (function (formula k)
    (define pairs '())
    (define terms (list-terms formula))
    (while (not (is-empty terms))
      (define ratio 1)
      (define others 1)
      (map-items
        (function (factor)
          (define split (split-ratio factor k))
          (if (= split nothing) (set others (multiply others factor))
              (do (set ratio (multiply ratio (first split))) (set others (multiply others (get-second split))))))
        (list-term-factors (first terms)))
      (if (= (list-polynomial-coefficients others k) nothing) (return nothing))
      (set pairs (prepend (list (math:simplify ratio) others) pairs))
      (set terms (rest terms)))
    (merge-pairs add pairs)))

; q with ratio*q(k + 1) - q(k) == polynomial, found from the highest power down.
(define find-shifted-polynomial
  (function (polynomial ratio k)
    (define known '())
    (define left (math:expand polynomial))
    (define total 0)
    (define rounds 0)
    (while (and (not (= left 0)) (< rounds 60))
      (set rounds (+ rounds 1))
      (define coefficients (drop-high-zeros (list-polynomial-coefficients left k)))
      (define degree (- (count-items coefficients) 1))
      (define lead (get-item-at coefficients degree))
      (define term
        (if (= ratio 1)
            (multiply (divide lead (+ degree 1)) (raise k (+ degree 1)))
            (multiply (divide lead (subtract ratio 1)) (raise k degree))))
      (set total (add total term))
      (set left
        (simplify-coefficients
          (subtract left (subtract (multiply ratio (math:replace term k (add k 1))) term)) k)))
    total))

; Expands, then simplifies each coefficient, so that a hidden 0 disappears.
(define simplify-coefficients
  (function (formula k)
    (define power -1)
    (build-sum
      (map-items
        (function (coefficient) (do (set power (+ power 1)) (math:expand (multiply (math:simplify coefficient) (raise k power)))))
        (list-polynomial-coefficients (math:expand formula) k)))))

; ---- Fractions that telescope ----

; c/(k + a) -> (a c), or nothing.
(define split-simple-fraction
  (function (term k)
    (define inverse (math:simplify (raise term -1)))
    (define coefficients (math:coefficients (math:expand inverse) k))
    (if (or (= coefficients nothing) (not (= (count-items coefficients) 3))) (return nothing))
    (define slope (get-second coefficients))
    (list (/ (get-third coefficients) slope) (/ 1 slope))))

; The sum of c/(k + a) is a finite one when the c add up to 0 and the a differ by whole numbers.
(define find-telescope
  (function (terms k)
    (define pairs (map-items (function (term) (split-simple-fraction term k)) terms))
    (if (contains-item pairs nothing) (return nothing))
    (define start (fold-items (function (low pair) (pick-lower low (first pair))) (first (first pairs)) pairs))
    (if (not (= (fold-items (function (sum pair) (+ sum (get-second pair))) 0 pairs) 0)) (return nothing))
    (if (has-item (function (pair) (not (is-integer (- (first pair) start)))) pairs) (return nothing))
    (if (has-item (function (pair) (> (- (first pair) start) 100)) pairs) (return nothing))
    (fold-items
      (function (total pair)
        (define shift start)
        (while (< shift (first pair))
          (set total (add total (multiply (get-second pair) (raise (add k shift) -1))))
          (set shift (+ shift 1)))
        total)
      0 pairs)))

(define list-fraction-terms
  (function (formula k)
    (define parts (math:split_fraction formula))
    (define bottom (math:coefficients (math:expand (get-third parts)) k))
    (define top (math:coefficients (math:expand (get-second parts)) k))
    (if (or (= bottom nothing) (= top nothing) (< (count-items bottom) 3)) nothing
        (get-list-items (math:partfrac formula k)))))

; F with F(k + 1) - F(k) == formula, or nothing.
(define find-antidifference
  (function (formula k)
    (define ratios (split-into-ratios (math:expand formula) k))
    (if (not (= ratios nothing))
        (return
          (build-sum
            (map-items
              (function (pair)
                (define found (find-shifted-polynomial (get-second pair) (first pair) k))
                (if (= (first pair) 1) found (multiply found (raise (first pair) k))))
              ratios))))
    (define fractions (list-fraction-terms formula k))
    (if (= fractions nothing) nothing (find-telescope fractions k))))

; ---- Endless sums ----

; 1 + 1/2^s + 1/3^s + ... for an even s, with Bernoulli's numbers.
(define compute-even-zeta
  (function (s)
    (define numbers '(1))
    (while (<= (count-items numbers) s)
      (define m (count-items numbers))
      (define total 0)
      (define j 0)
      (map-items (function (number) (do (set total (+ total (* (compute-binomial-coefficient (+ m 1) j) number))) (set j (+ j 1)))) numbers)
      (set numbers (join-lists numbers (list (/ (- total) (+ m 1))))))
    (multiply (/ (* (get-size (get-item-at numbers s)) (raise-number 2 (- s 1))) (compute-factorial s)) (raise 'π s))))

; c/k^s with an even s, summed from start without end. nothing for other terms.
(define sum-inverse-power
  (function (term k start)
    (define constant (multiply term 1))
    (define power 0)
    (map-items
      (function (factor)
        (if (and (is-call-to '^ factor) (= (get-second factor) k) (is-integer (get-third factor)))
            (do (set power (- (get-third factor))) (set constant (math:simplify (divide term factor))))))
      (list-term-factors term))
    (if (or (contains-variable constant k) (< power 2) (not (is-integer (/ power 2))) (> power 40)
            (not (is-integer start)) (< start 1) (> start 1000))
        (return nothing))
    (multiply constant
      (subtract (compute-even-zeta power) (add-terms-between (raise k (- power)) k 1 (- start 1))))))

; c*r^k/k! summed from start without end is c*exp(r), without its first terms.
(define sum-factorial-series
  (function (formula k start)
    (define bottom (raise (list 'gamma (add k 1)) -1))
    (define constant (math:simplify (divide formula bottom)))
    (if (or (contains-item (list-calls constant) 'gamma) (not (is-integer start)) (< start 0) (> start 1000)) (return nothing))
    (define ratios (split-into-ratios constant k))
    (if (or (= ratios nothing) (has-item (function (pair) (contains-variable (get-second pair) k)) ratios)) (return nothing))
    (subtract
      (build-sum
        (map-items (function (pair) (multiply (get-second pair) (call-known-function 'exp (first pair)))) ratios))
      (add-terms-between formula k 0 (- start 1)))))

(define list-calls
  (function (formula)
    (if (is-list formula)
        (fold-items (function (names part) (join-lists names (list-calls part))) (list (first formula)) (rest formula))
        '())))

; The limit of F, where a term with an unknown ratio, like x^k, counts as 0: the sum converges
; only then.
(define find-endless-limit
  (function (antidifference k)
    (build-sum-of-limits
      (map-items
        (function (term)
          (define ratios (split-into-ratios term k))
          (if (and (not (= ratios nothing)) (not (is-empty (list-variables (first (first ratios))))) )
              0
              (find-limit term k '∞ 1)))
        (list-terms (math:expand antidifference))))))

(define build-sum-of-limits
  (function (limits)
    (define endless (keep-items is-infinite limits))
    (if (contains-item limits nothing) nothing
    (if (is-empty endless) (build-sum limits)
    (if (is-empty (rest (merge-roots '() endless))) (first endless) nothing)))))

(define sum-without-end
  (function (formula k start)
    (define series (sum-factorial-series formula k start))
    (if (not (= series nothing)) (return series))
    (define terms (list-terms (math:expand formula)))
    (define fractions (list-fraction-terms formula k))
    (if (not (= fractions nothing)) (set terms fractions))
    ; The terms 1/k^2 and 1/k^4 have known sums. The rest must telescope.
    (define known 0)
    (define others
      (keep-items
        (function (term)
          (define value (sum-inverse-power term k start))
          (if (= value nothing) true (do (set known (add known value)) false)))
        terms))
    (if (is-empty others) (return known))
    (define rest-formula (build-sum others))
    (define antidifference (find-antidifference rest-formula k))
    (if (= antidifference nothing)
        (return (if (= (find-limit (multiply formula k) k '∞ 1) nothing) nothing
                    (find-divergence formula k))))
    (define end (find-endless-limit antidifference k))
    (if (= end nothing) (set end (find-limit antidifference k '∞ 1)))
    (if (= end nothing) nothing
    (if (is-infinite end) end
        (add known (subtract end (math:replace antidifference k start)))))))

; When k*formula tends to a number other than 0, the terms are like c/k, and their sum has no end.
(define find-divergence
  (function (formula k)
    (define size (find-limit (multiply formula k) k '∞ 1))
    (if (= size nothing) nothing
    (if (is-infinite size) size
        (do (define sign (find-coefficient-sign size))
            (if (= sign 1) '∞ (if (= sign -1) '(* -1 ∞) nothing)))))))

; ---- sum and product ----

(define add-terms-between
  (function (formula k start end) (combine-terms-between add 0 formula k start end)))

(define combine-terms-between
  (function (combine empty-value formula k start end)
    (if (> (- end start) maximum-added-terms)
        (fail "a sum or a product adds up to" maximum-added-terms "terms one by one, got" (+ (- end start) 1)))
    (define total empty-value)
    (while (<= start end)
      (set total (combine total (math:replace formula k start)))
      (set start (+ start 1)))
    total))

(define check-sum-bounds
  (function (name k start end)
    (if (or (and (is-number start) (not (is-integer start))) (and (is-number end) (not (is-integer end))))
        (fail name "counts between whole numbers, like" (join-texts name "(k^2, k, 1, 10)")))))

; True for sum(formula, k, a, b): four arguments whose second one is an unknown.
(define has-sum-bounds
  (function (arguments)
    (and (= (count-items arguments) 4) (is-unknown (get-second arguments)))))

(define sum-between
  (function (arguments)
    (define formula (expect-formula (first arguments)))
    (define k (get-second arguments))
    (define start (expect-formula (get-third arguments)))
    (define end (expect-formula (get-item-at arguments 3)))
    (check-sum-bounds "sum" k start end)
    (define fail-sum
      (function () (fail (join-texts "cannot sum " (format-math formula) " from " (format-math start) " to " (format-math end) " yet"))))
    (if (are-numbers start end)
        (if (or (< (- end start) maximum-added-terms)) (return (add-terms-between formula k start end))))
    (if (is-infinity end)
        (do (define value (sum-without-end formula k start))
            (if (= value nothing) (fail-sum))
            (return (math:simplify value))))
    (define antidifference (find-antidifference formula k))
    (if (= antidifference nothing) (fail-sum))
    (math:simplify
      (subtract (math:replace antidifference k (add end 1)) (math:replace antidifference k start)))))

(define multiply-between
  (function (arguments)
    (define formula (expect-formula (first arguments)))
    (define k (get-second arguments))
    (define start (get-third arguments))
    (define end (get-item-at arguments 3))
    (check-sum-bounds "product" k start end)
    (if (are-numbers start end) (return (combine-terms-between multiply 1 formula k start end)))
    (if (contains-variable formula k)
        (fail (join-texts "product needs numbers as bounds here, got " (format-math start) " and " (format-math end))))
    (raise formula (add 1 (subtract end start)))))
