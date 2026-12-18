; Numeric methods, for when exact math gives up: roots (fzero), definite integrals (integral) and
; differential equations (ode). Formulas run on floats, compiled once per floats-map call, and
; many points go through each call. Results are decimals that print with 10 digits, like approx.
;
; Numbers read back from floats keep 17 digits (floats-get-decimal). They are marked as
; approximate, so lisp arithmetic on them rounds to 15 digits and fractions never grow.

(define numeric-digits 10)

; ---- Reading arguments ----

(define find-absolute-number (function (number) (if (< number 0) (- 0 number) number)))
(define pick-larger-number (function (a b) (if (> a b) a b)))
(define pick-smaller-number (function (a b) (if (< a b) a b)))

; pi or 1/3 -> a number. Fails for a formula with unknowns.
(define read-numeric-argument
  (function (name what value)
    (define number (if (is-number value) value (approximate-formula value 17)))
    (if (not (is-number number))
        (fail name "needs a real number for" (join-texts what ",") "got" (format-math value)))
    number))

; The one unknown of formula, or the named one. A formula without unknowns uses x.
(define find-numeric-unknown
  (function (name formula named example)
    (define unknowns (list-variables formula))
    (if (not (= named nothing))
        (do
          (if (not (is-unknown named)) (fail name "needs an unknown as its last argument, got" (format-math named)))
          (define others (keep-items (function (u) (not (= u named))) unknowns))
          (if (not (is-empty others))
              (fail name "needs numbers for every other unknown, got" (format-math (build-list others))))
          (return named)))
    (if (> (count-items unknowns) 1)
        (fail name "needs a formula of one unknown, this one has"
              (join-texts (format-math (build-list unknowns)) ". Name it last, like " example)))
    (if (is-empty unknowns) 'x (first unknowns))))

; floats-map takes its vectors as separate arguments: up to 9 of them here.
(define map-formula-over-vectors
  (function (formula names vectors)
    (define size (count-items vectors))
    (define v (function (position) (get-item-at vectors position)))
    (if (= size 1) (floats-map formula names (v 0))
    (if (= size 2) (floats-map formula names (v 0) (v 1))
    (if (= size 3) (floats-map formula names (v 0) (v 1) (v 2))
    (if (= size 4) (floats-map formula names (v 0) (v 1) (v 2) (v 3))
    (if (= size 5) (floats-map formula names (v 0) (v 1) (v 2) (v 3) (v 4))
    (if (= size 6) (floats-map formula names (v 0) (v 1) (v 2) (v 3) (v 4) (v 5))
    (if (= size 7) (floats-map formula names (v 0) (v 1) (v 2) (v 3) (v 4) (v 5) (v 6))
    (if (= size 8) (floats-map formula names (v 0) (v 1) (v 2) (v 3) (v 4) (v 5) (v 6) (v 7))
    (if (= size 9) (floats-map formula names (v 0) (v 1) (v 2) (v 3) (v 4) (v 5) (v 6) (v 7) (v 8))
        (fail "ode solves up to 8 equations at once"))))))))))))

; The formula at one point, with 17 digits. nothing when it is not finite there.
(define evaluate-formula-at-point
  (function (formula x point)
    (floats-get-decimal (floats-map formula (list x) (floats point)) 0 numeric-digits)))

; ---- Roots ----

(document 'fzero "Numeric" "fzero(formula, a, b) or fzero(formula, x0)" "A root of formula, as a decimal: between a and b where formula changes sign (Brent's method), or near x0 (Newton's method with the exact derivative)."
  '(("formula" "a formula of one unknown, or an equation like cos(x) == x")
   ("a, b" "the ends of a range where formula changes sign")
   ("x0" "instead of a and b: a start for Newton's method")
   ("unknown" "optional, last: the unknown when formula has several"))
  "unknown x; fzero(cos(x) - x, 0, 1)")

(define math:fzero
  (function (arguments)
    (define size (count-items arguments))
    (if (or (< size 2) (> size 4))
        (fail "write fzero(formula, a, b) or fzero(formula, x0), like fzero(cos(x) - x, 0, 1)"))
    (define named (if (is-unknown (get-item-at arguments (- size 1))) (get-item-at arguments (- size 1)) nothing))
    (if (not (= named nothing)) (set size (- size 1)))
    (define formula (convert-equation-to-formula (first arguments)))
    (define x (find-numeric-unknown "fzero" formula named "fzero(a*x - 1, 0, 2, x)"))
    (if (= size 3)
        (find-bracketed-root formula x
          (read-numeric-argument "fzero" "a" (get-second arguments))
          (read-numeric-argument "fzero" "b" (get-third arguments)))
        (if (= size 2)
            (find-root-with-newton formula x (read-numeric-argument "fzero" "x0" (get-second arguments)))
            (fail "write fzero(formula, a, b) or fzero(formula, x0), like fzero(cos(x) - x, 0, 1)")))))

(define evaluate-finite-formula
  (function (formula x point)
    (define value (evaluate-formula-at-point formula x point))
    (if (= value nothing) (fail "fzero: the formula is not finite at" (format-math (approximate-formula point numeric-digits))))
    value))

(define have-same-sign
  (function (a b) (or (and (> a 0) (> b 0)) (and (< a 0) (< b 0)))))

; Brent's method: inverse quadratic or secant steps, and a bisection when they go astray.
(define find-bracketed-root
  (function (formula x a b)
    (define fa (evaluate-finite-formula formula x a))
    (define fb (evaluate-finite-formula formula x b))
    (if (= fa 0) (return (approximate-formula a numeric-digits)))
    (if (= fb 0) (return (approximate-formula b numeric-digits)))
    (if (have-same-sign fa fb)
        (fail "fzero needs a sign change between a and b: the formula is"
              (format-math (approximate-formula fa 4)) "at" (format-math a) "and"
              (format-math (approximate-formula fb 4)) "at" (join-texts (format-math b) ". Try other ends, or fzero(formula, x0)")))
    (define largest-end-value (pick-larger-number (find-absolute-number fa) (find-absolute-number fb)))
    (define c a) (define fc fa)
    (define d (- b a)) (define e d)
    (define iteration 0)
    (while (< iteration 200)
      (set iteration (+ iteration 1))
      (if (have-same-sign fb fc)
          (do (set c a) (set fc fa) (set d (- b a)) (set e d)))
      (if (< (find-absolute-number fc) (find-absolute-number fb))
          (do (set a b) (set b c) (set c a) (set fa fb) (set fb fc) (set fc fa)))
      (define tolerance (+ (* 4/1000000000000000 (find-absolute-number b)) 1/1000000000000000000000000000000))
      (define middle (/ (- c b) 2))
      (if (or (= fb 0) (<= (find-absolute-number middle) tolerance))
          (return (check-bracketed-root b fb largest-end-value)))
      (if (and (>= (find-absolute-number e) tolerance) (> (find-absolute-number fa) (find-absolute-number fb)))
          (do
            (define s (/ fb fa))
            (define p 0) (define q 0)
            (if (= a c)
                (do (set p (* 2 middle s)) (set q (- 1 s)))
                (do
                  (define qa (/ fa fc)) (define r (/ fb fc))
                  (set p (* s (- (* 2 middle qa (- qa r)) (* (- b a) (- r 1)))))
                  (set q (* (- qa 1) (- r 1) (- s 1)))))
            (if (> p 0) (set q (- 0 q)) (set p (- 0 p)))
            (if (< (* 2 p) (pick-smaller-number (- (* 3 middle q) (find-absolute-number (* tolerance q)))
                                                (find-absolute-number (* e q))))
                (do (set e d) (set d (/ p q)))
                (do (set d middle) (set e d))))
          (do (set d middle) (set e d)))
      (set a b) (set fa fb)
      (set b (if (> (find-absolute-number d) tolerance) (+ b d) (if (> middle 0) (+ b tolerance) (- b tolerance))))
      (set fb (evaluate-finite-formula formula x b)))
    (check-bracketed-root b fb largest-end-value)))

; A sign change without a root is a jump or a pole, like 1/x around 0.
(define check-bracketed-root
  (function (root value largest-end-value)
    (if (> (find-absolute-number value) largest-end-value)
        (fail "fzero found a sign change at" (format-math (approximate-formula root numeric-digits))
              "but no root: the formula jumps or has a pole there"))
    (approximate-formula root numeric-digits)))

; Newton's method: x - f(x)/f'(x), with the exact derivative, compiled once as one step.
(define find-root-with-newton
  (function (formula x start)
    (define step-formula
      (list '+ x (list '* -1 formula (list '^ (math:derive formula x) -1))))
    (define point start)
    (define iteration 0)
    (while (< iteration 100)
      (set iteration (+ iteration 1))
      (define next (floats-get-decimal (floats-map step-formula (list x) (floats point)) 0 numeric-digits))
      (if (= next nothing)
          (fail "fzero: Newton's method stopped at" (format-math (approximate-formula point numeric-digits))
                "where the derivative is 0 or the formula is not finite. Try another start, or fzero(formula, a, b)"))
      (define change (find-absolute-number (- next point)))
      (set point next)
      (if (<= change (* 1/1000000000000 (+ 1 (find-absolute-number point))))
          (return (approximate-formula point numeric-digits))))
    (fail "fzero: Newton's method did not converge from"
          (join-texts (format-math start) ". Try another start, or a range where the formula changes sign: fzero(formula, a, b)"))))

; ---- Integrals ----

; Gauss-Kronrod 7-15 on [-1, 1]: the 15 Kronrod nodes, their weights, and the weights of the
; 7 Gauss nodes among them (0 elsewhere). |Kronrod - Gauss| estimates the error.
(define kronrod-nodes
  (floats -0.991455371120812639206854697526329 -0.949107912342758524526189684047851
          -0.864864423359769072789712788640926 -0.741531185599394439863864773280788
          -0.586087235467691130294144845693013 -0.405845151377397166906606412076961
          -0.207784955007898467600689403773245 0
          0.207784955007898467600689403773245 0.405845151377397166906606412076961
          0.586087235467691130294144845693013 0.741531185599394439863864773280788
          0.864864423359769072789712788640926 0.949107912342758524526189684047851
          0.991455371120812639206854697526329))

(define kronrod-weights
  (floats 0.022935322010529224963732008058970 0.063092092629978553290700663189204
          0.104790010322250183839876322541518 0.140653259715525918745189590510238
          0.169004726639267902826583426598550 0.190350578064785409913256402421014
          0.204432940075298892414161999234649 0.209482141084727828012999174891714
          0.204432940075298892414161999234649 0.190350578064785409913256402421014
          0.169004726639267902826583426598550 0.140653259715525918745189590510238
          0.104790010322250183839876322541518 0.063092092629978553290700663189204
          0.022935322010529224963732008058970))

(define gauss-weights
  (floats 0 0.129484966168869693270611432679082 0 0.279705391489276667901467771423780
          0 0.381830050505118944950369775488975 0 0.417959183673469387755102040816327
          0 0.381830050505118944950369775488975 0 0.279705391489276667901467771423780
          0 0.129484966168869693270611432679082 0))

(document 'integral "Numeric" "integral(formula, a, b)" "The definite integral of formula from a to b, as a decimal: adaptive Gauss-Kronrod, to about 10 digits. For when integrate finds no exact antiderivative."
  '(("formula" "a formula of one unknown")
   ("a, b" "the bounds, real numbers")
   ("unknown" "optional, last: the unknown when formula has several"))
  "unknown x; integral(exp(-x^2), 0, 1)")

(define math:integral
  (function (arguments)
    (define size (count-items arguments))
    (if (not (or (= size 3) (= size 4)))
        (fail "write integral(formula, a, b), like integral(exp(-x^2), 0, 1)"))
    (define formula (expect-formula (first arguments)))
    (define x (find-numeric-unknown "integral" formula (if (= size 4) (get-item-at arguments 3) nothing)
                                    "integral(a*x, 0, 1, x)"))
    (define a (read-numeric-argument "integral" "a" (get-second arguments)))
    (define b (read-numeric-argument "integral" "b" (get-third arguments)))
    (if (= a b) (return 0))
    (if (> a b) (return (multiply -1 (integrate-numerically formula x b a))))
    (integrate-numerically formula x a b)))

; Every round evaluates the 15 nodes of all open intervals in one floats-map call. An interval
; whose error is within its share of the tolerance is done; the others split in two.
(define integrate-numerically
  (function (formula x a b)
    (define lefts (floats a))
    (define rights (floats b))
    (define done (floats 0))
    (define total-width (- b a))
    (define round 0)
    (while (> (floats-count lefts) 0)
      (set round (+ round 1))
      (define size (floats-count lefts))
      (define centers (floats-map '(* 1/2 (+ l r)) '(l r) lefts rights))
      (define halves (floats-map '(* 1/2 (+ r (* -1 l))) '(l r) lefts rights))
      (define positions (floats-range 0 1 (* 15 size)))
      (define owners (floats-map '(floor (* (+ k 1/2) 1/15)) 'k positions))
      (define nodes (floats-map '(+ k (* -15 o)) '(k o) positions owners))
      (define half-widths (floats-select halves owners))
      (define xs (floats-map '(+ c (* h n)) '(c h n) (floats-select centers owners) half-widths
                             (floats-select kronrod-nodes nodes)))
      (define values (floats-multiply half-widths (floats-map formula (list x) xs)))
      (define kronrod (floats-sum-groups (floats-multiply values (floats-select kronrod-weights nodes)) 15))
      (define gauss (floats-sum-groups (floats-multiply values (floats-select gauss-weights nodes)) 15))
      (define estimate (floats-add done (floats-sum-groups kronrod size)))
      (if (= (floats-get-decimal estimate 0 numeric-digits) nothing)
          (fail "integral: the formula is not finite between" (format-math a) "and" (format-math b)))
      ; The last rounds take every interval: the estimate is as good as it gets.
      (define is-last-round (or (>= round 120) (> size 2000)))
      (define accepted
        (if is-last-round
            (floats-map '(+ 1 (* 0 k)) 'k kronrod)
            (floats-map (list 'step (list '+ (list '* '(+ 1/100000000000000 (* 1/100000000000 (abs total))) 'h 2 (/ 1 total-width))
                                            '(* -1 (abs (+ k (* -1 g))))))
                        '(total h k g) estimate halves kronrod gauss)))
      (define flags (rest (floats-to-list accepted)))
      (define kept '())
      (define split '())
      (define index 0)
      (map-items
        (function (flag)
          (if (> flag 0) (set kept (prepend index kept)) (set split (prepend index split)))
          (set index (+ index 1)))
        flags)
      (if (not (is-empty kept))
          (set done (floats-add done (floats-sum-groups (floats-select kronrod (floats kept)) (count-items kept)))))
      (if (is-empty split)
          (do (set lefts (floats)) (set rights (floats)))
          (do
            (define open (floats split))
            (define middles (floats-select centers open))
            (set lefts (floats-join (floats-select lefts open) middles))
            (set rights (floats-join middles (floats-select rights open))))))
    (floats-get-decimal done 0 numeric-digits)))

; ---- Differential equations ----

; Dormand-Prince 5(4): the stage coefficients, the 5th order weights (the last stage row) and
; the differences with the 4th order weights, which estimate the error.
(define dormand-prince-stages
  '((1/5)
    (3/40 9/40)
    (44/45 -56/15 32/9)
    (19372/6561 -25360/2187 64448/6561 -212/729)
    (9017/3168 -355/33 46732/5247 49/176 -5103/18656)
    (35/384 0 500/1113 125/192 -2187/6784 11/84)))

(define dormand-prince-times '(0 1/5 3/10 4/5 8/9 1 1))
(define dormand-prince-errors '(71/57600 0 -71/16695 71/1920 -17253/339200 22/525 -1/40))
(define ode-grid-intervals 100)

(document 'ode "Numeric" "ode(formula, y0, t0, t1)" "Solves y' = formula from y(t0) = y0 (Dormand-Prince, adaptive steps). Gives 101 rows [t, y] from t0 to t1. A list of formulas solves a system: rows [t, y1, y2, ...]. plot_points draws them."
  '(("formula" "y' as a formula of t and y. For a system: a list, one formula per unknown")
   ("y0" "the value at t0. For a system: a list")
   ("t0, t1" "where the solution starts and ends")
   ("unknowns" "optional, last: the unknowns, like [x, v]. Default: y, or y1, y2, ... for a system"))
  "unknown t, y; ode(-2*y + sin(t), 1, 0, 5)")

(define math:ode
  (function (arguments)
    (define size (count-items arguments))
    (if (not (or (= size 4) (= size 5)))
        (fail "write ode(formula, y0, t0, t1), like ode(-2*y, 1, 0, 5) with unknown t, y"))
    (define is-system (is-call-to '[] (first arguments)))
    (define formulas (if is-system (get-list-items (first arguments)) (list (first arguments))))
    (define starts (if (is-call-to '[] (get-second arguments)) (get-list-items (get-second arguments)) (list (get-second arguments))))
    (if (not (= (count-items formulas) (count-items starts)))
        (fail "ode needs one start value per formula: got" (count-items formulas) "formulas and" (count-items starts) "values"))
    (define names (choose-ode-unknowns formulas (if (= size 5) (get-item-at arguments 4) nothing) is-system))
    (map-items (function (formula) (check-ode-formula formula names)) formulas)
    (define t0 (read-numeric-argument "ode" "t0" (get-third arguments)))
    (define t1 (read-numeric-argument "ode" "t1" (get-item-at arguments 3)))
    (if (= t0 t1) (fail "ode needs t1 different from t0"))
    (solve-ode-on-grid formulas names (map-items (function (value) (read-numeric-argument "ode" "y0" value)) starts) t0 t1)))

(define choose-ode-unknowns
  (function (formulas named is-system)
    (if (= named nothing)
        (if is-system
            (do
              (define index 0)
              (map-items (function (formula) (set index (+ index 1)) (make-symbol (join-texts "y" (format-value index)))) formulas))
            (list 'y))
        (do
          (define names (if (is-call-to '[] named) (get-list-items named) (list named)))
          (if (not (= (count-items names) (count-items formulas)))
              (fail "ode needs one unknown per formula, like ode([v, -x], [1, 0], 0, 10, [x, v])"))
          (map-items (function (name) (if (not (is-unknown name)) (fail "ode expects unknowns to name, got" (format-math name)))) names)
          names))))

(define check-ode-formula
  (function (formula names)
    (define others (keep-items (function (u) (not (or (= u 't) (contains-item names u)))) (list-variables formula)))
    (if (not (is-empty others))
        (fail "ode: the formula" (format-math formula) "uses"
              (join-texts (format-math (build-list others)) ". It may use t and " (join-with ", " (map-items format-value names))
                          ". Name the unknowns last, like ode([v, -x], [1, 0], 0, 10, [x, v])")))))

; The derivatives at time t and state ys (floats, one per unknown), as floats.
(define evaluate-ode-derivatives
  (function (formulas names time ys)
    (define index -1)
    (define parts
      (map-items (function (name) (set index (+ index 1)) (floats-slice ys index (+ index 1))) names))
    (floats-join
      (map-items (function (formula) (map-formula-over-vectors formula (prepend 't names) (prepend (floats time) parts)))
                 formulas))))

; state + h * (a1 k1 + a2 k2 + ...), item by item.
(define combine-ode-stages
  (function (state h coefficients stages)
    (define names '())
    (define terms '())
    (define index 0)
    (map-items
      (function (coefficient)
        (define name (make-symbol (join-texts "k" (format-value index))))
        (set names (join-lists names (list name)))
        (set terms (join-lists terms (list (list '* coefficient name))))
        (set index (+ index 1)))
      coefficients)
    (map-formula-over-vectors (list '+ 'y (list '* 'h (prepend '+ terms)))
                              (join-lists '(y h) names)
                              (join-lists (list state (floats h)) (take-items (count-items coefficients) stages)))))

; One Dormand-Prince step from (time, state) with derivative first. Returns
; (new-state last-derivative error), error 1 at the tolerance.
(define take-dormand-prince-step
  (function (formulas names time state start-derivative h)
    (define stages (list start-derivative))
    (define times (rest dormand-prince-times))
    (map-items
      (function (coefficients)
        (define stage-state (combine-ode-stages state h coefficients stages))
        (set stages (join-lists stages (list (evaluate-ode-derivatives formulas names (+ time (* (first times) h)) stage-state))))
        (set times (rest times)))
      dormand-prince-stages)
    ; The last stage ran at the new state, which is the 5th order result.
    (define new-state (combine-ode-stages state h (get-item-at dormand-prince-stages 5) stages))
    (define error-vector (combine-ode-stages (floats-multiply state 0) h dormand-prince-errors stages))
    (define scaled
      (floats-map '(abs (* e (^ (+ 1/1000000000 (* 1/10000000 (abs y))) -1))) '(e y) error-vector new-state))
    (list new-state (get-item-at stages 6) (floats-get-decimal (floats-sum-groups (floats-map '(^ s 2) 's scaled) (floats-count scaled)) 0 numeric-digits))))

; Steps land on each of the 101 grid times, smaller between them when the error asks.
(define solve-ode-on-grid
  (function (formulas names starts t0 t1)
    (define state (floats starts))
    (define time t0)
    (define derivative (evaluate-ode-derivatives formulas names time state))
    (define grid-step (/ (- t1 t0) ode-grid-intervals))
    (define direction (if (> grid-step 0) 1 -1))
    (define size (find-absolute-number grid-step))
    (define rows (list (build-ode-row time state)))
    (define steps 0)
    (define index 1)
    (while (<= index ode-grid-intervals)
      (define target (+ t0 (* index grid-step)))
      (define remaining (find-absolute-number (- target time)))
      (define lands (>= size remaining))
      (define h (* direction (if lands remaining size)))
      (define result (take-dormand-prince-step formulas names time state derivative h))
      (define error (get-third result))
      (set steps (+ steps 1))
      (if (> steps 20000) (fail "ode: too many steps near t =" (format-math (approximate-formula time numeric-digits))))
      (if (= error nothing)
          (fail "ode: the solution is not finite near t ="
                (join-texts (format-math (approximate-formula time numeric-digits)) ". It may blow up there")))
      (if (<= error (count-items formulas))
          (do
            (set state (first result))
            (set derivative (get-second result))
            (set time (if lands target (+ time h)))
            (if lands
                (do (set rows (prepend (build-ode-row time state) rows))
                    (set index (+ index 1))))))
      ; The error is a sum of squares: its 10th root gives the usual 1/5 power.
      (define ratio (/ error (count-items formulas)))
      (define factor
        (if (= ratio 0) 5
            (pick-smaller-number 5 (pick-larger-number 1/5
              (floats-get-decimal (floats-map '(* 9/10 (^ r -1/10)) 'r (floats ratio)) 0 numeric-digits)))))
      (set size (pick-smaller-number (find-absolute-number grid-step) (* (find-absolute-number h) factor)))
      (if (< size (* 1/1000000000000 (find-absolute-number (- t1 t0))))
          (fail "ode: the step became too small near t ="
                (join-texts (format-math (approximate-formula time numeric-digits)) ". The solution may blow up there"))))
    (build-list (reverse-items rows))))

(define build-ode-row
  (function (time state)
    (define values
      (map-items (function (position) (floats-get-decimal state position numeric-digits))
                 (rest (floats-to-list (floats-range 0 1 (floats-count state))))))
    (build-list (prepend (approximate-formula time numeric-digits) values))))

; ---- Drawing rows ----

(document 'plot_points "Numeric" "plot_points(rows, labels...)" "Draws rows [t, y1, y2, ...] on a scope: each y against t, or y2 against y1 in XY. t must be evenly spaced, like the rows of ode."
  '(("rows" "a list of rows [t, y1, ...], like ode gives")
   ("labels..." "optional texts that name the channels"))
  "unknown t, y; plot_points(ode(-y, 1, 0, 5))")

(define math:plot_points
  (function (arguments)
    (if (is-empty arguments) (fail "write plot_points(rows), like plot_points(ode(-y, 1, 0, 5))"))
    (define rows (map-items get-list-items (get-list-items (first arguments))))
    (if (< (count-items rows) 2) (fail "plot_points needs at least 2 rows [t, y]"))
    (define width (count-items (first rows)))
    (if (< width 2) (fail "plot_points needs rows [t, y1, ...], with at least 2 numbers"))
    (if (has-item (function (row) (not (= (count-items row) width))) rows)
        (fail "plot_points needs rows of the same length"))
    (define columns '())
    (define position 0)
    (while (< position width)
      (define column-position position)
      (set columns (join-lists columns (list (floats (map-items (function (row) (read-numeric-argument "plot_points" "a row" (get-item-at row column-position))) rows)))))
      (set position (+ position 1)))
    (define times (first columns))
    (define start (floats-get-decimal times 0 numeric-digits))
    (define step (/ (- (floats-get-decimal times (- (count-items rows) 1) numeric-digits) start) (- (count-items rows) 1)))
    (if (not (> step 0)) (fail "plot_points needs rising times in the first column"))
    (define gaps (floats-map '(abs (+ (* (+ t (* -1 s)) (^ h -1)) (* -1 (floor (+ (* (+ t (* -1 s)) (^ h -1)) 1/2))))) '(t s h) times (floats start) (floats step)))
    (if (> (floats-max gaps) 1/1000) (fail "plot_points needs evenly spaced times in the first column"))
    (define labels (rest arguments))
    (define index 0)
    (define channels
      (map-items
        (function (column)
          (set index (+ index 1))
          (list (if (<= index (count-items labels)) (get-item-at labels (- index 1))
                    (if (= width 2) "y" (join-texts "y" (format-value index))))
                ""))
        (rest columns)))
    (move-scope-start
      (build-scope-picture channels step (rest columns) nothing
        (list nothing "rows of numbers: t across" "yt" nothing nothing))
      start)))

; Scope runs start at 0: the rows start at their first t.
(define move-scope-start
  (function (picture start)
    (define previous nothing)
    (list 'picture
      (map-items
        (function (item)
          (define moved
            (if (and (= previous "transient") (is-call-to 'json-object item))
                (prepend 'json-object (prepend "start" (prepend start (rest (rest (rest item))))))
                item))
          (set previous item)
          moved)
        (get-second picture)))))
