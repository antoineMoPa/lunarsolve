; Solving equations, over the complex numbers.
;
;   solve(x^2 == 4, x)                       -> [-2, 2]
;   solve(y == x^3 + 2, x)                   -> the three cube roots of y - 2
;   solve([x + y == 3, x - y == 1], [x, y])  -> [[x == 2, y == 1]], one list per solution
;
; For one equation, solve tries in order:
;   1. a polynomial of x, once the fractions of x are multiplied out: exact roots up to degree 2,
;      roots that are fractions, x^n = c, polynomials of x^k, then numeric roots for the rest.
;   2. undoing what surrounds x when it appears once: + a, * a, ^n, sqrt, exp, ln, abs.
;   3. a polynomial of one part of x, like exp(x) or sqrt(x): its roots, then undoing that part.
; Roots that make a denominator 0, or that undoing adds (like sqrt(x) == -1), are left out.
; A list of equations is solved one unknown at a time, by substitution.

(define maximum-cleared-denominators 10)
; Rational roots try the divisors of the first and last coefficients, up to this size.
(define maximum-rational-root-search 1000000000000)

; ---- Equations ----

; x^2 == 4 -> x^2 - 4. A formula alone means formula == 0.
(define convert-equation-to-formula
  (function (equation)
    (if (= equation true) 0
    (if (= equation false) 1
    (if (is-call-to '== equation) (subtract (get-second equation) (get-third equation))
    (if (is-comparison equation)
        (fail "solve needs an equation written with ==, got" (format-math equation))
    (if (is-formula equation) equation
        (fail "solve needs an equation, like x^2 == 4, got" (format-math equation)))))))))

(define find-only-unknown
  (function (formula)
    (define unknowns (list-variables formula))
    (if (is-empty unknowns) (fail "solve needs an equation with an unknown, like x^2 == 4"))
    (if (> (count-items unknowns) 1)
        (fail "name the unknown to solve for, like solve(a*x == 1, x). This equation has"
              (format-math (build-list unknowns))))
    (first unknowns)))

(define expect-unknown
  (function (x)
    (if (not (is-unknown x))
        (fail "solve needs an unknown to solve for, declared with unknown, got" (format-math x)))
    x))

; Keeps the first of equal roots.
(define merge-roots
  (function (roots more)
    (fold-items
      (function (kept root) (if (contains-item kept root) kept (join-lists kept (list root))))
      roots
      more)))

(define is-zero (function (value) (= value 0)))

; True only for a number, real or complex, that is not 0. A formula of unknowns may be 0.
(define is-clearly-nonzero
  (function (value)
    (define parts (split-complex value))
    (if (= parts nothing) false
    (if (not (and (is-number (first parts)) (is-number (get-second parts)))) false
        (do
          (define size (+ (get-size (first parts)) (get-size (get-second parts))))
          (if (or (is-approximate (first parts)) (is-approximate (get-second parts)))
              (> size 1/1000000)
              (not (= size 0))))))))

; ---- One equation ----

; The roots of formula == 0, as a lisp list.
(define solve-formula
  (function (formula x)
    (if (not (contains-variable formula x))
        (if (is-clearly-nonzero (math:simplify formula)) (return '())
        (if (= (math:simplify formula) 0)
            (fail "every value of" (format-math x) "solves this equation")
            (return '()))))
    (if (or (contains-call-to 'relu formula x) (contains-call-to 'step formula x))
        (return (solve-by-pieces formula x)))
    (define cleared (clear-denominators formula x))
    (define coefficients (list-polynomial-coefficients (first cleared) x))
    (define roots
      (if (= coefficients nothing)
          (keep-items
            (function (root) (not (is-clearly-nonzero (math:simplify (math:replace formula x root)))))
            (solve-by-undoing formula 0 x))
          (solve-polynomial coefficients)))
    ; A root that makes a denominator 0 is no root.
    (keep-items
      (function (root)
        (not (has-item
               (function (denominator) (= (math:simplify (math:replace denominator x root)) 0))
               (get-second cleared))))
      roots)))

; relu(u) and step(u) have one formula where u is above 0, and another below. A root counts when it
; solves the formula as it was written.
(define solve-by-pieces
  (function (formula x)
    (define is-zero-somewhere false)
    (define found
      (fold-items
        (function (roots choice)
          (define clean (math:simplify choice))
          (if (contains-variable clean x) (merge-roots roots (solve-formula clean x))
              (do (if (= clean 0) (set is-zero-somewhere true)) roots)))
        '() (remove-piecewise-parts formula x)))
    (if is-zero-somewhere
        (if (has-item (function (piece) (not (= (get-low piece) (get-high piece))))
                      (list-pieces (solve-comparison (list '== formula 0) x)))
            (fail "a whole range of" (format-math x) "solves this equation. To get it, write <= or >= instead of ==")))
    (keep-items
      (function (root) (not (is-clearly-nonzero (math:simplify (math:replace formula x root)))))
      found)))

; ---- Fractions ----

; Multiplies formula by its denominators that contain x: 1/x - 2 -> (1 - 2x, (x)).
; Returns the new formula and the denominators.
(define clear-denominators
  (function (formula x)
    (define denominators '())
    (define rounds 0)
    (define current (math:expand formula))
    (while (< rounds maximum-cleared-denominators)
      (define found (find-denominator current x))
      (if (= found nothing) (return (list current denominators)))
      (define base (first found))
      (set denominators (prepend base denominators))
      (define multiplier (build-power base (get-second found)))
      (set current
        (build-sum
          (map-items (function (term) (math:expand (multiply term multiplier))) (list-terms current))))
      (set rounds (+ rounds 1)))
    (list current denominators)))

; The first base raised to a negative number that contains x, with the largest such exponent
; turned positive: x^-2 + x^-1 -> (x 2). nothing when there is none.
(define find-denominator
  (function (formula x)
    (define powers
      (keep-items
        (function (factor)
          (and (is-call-to '^ factor) (is-number (get-third factor)) (< (get-third factor) 0)
               (contains-variable (get-second factor) x)))
        (fold-items
          (function (found term) (join-lists found (list-term-factors term)))
          '()
          (list-terms formula))))
    (if (is-empty powers) nothing
        (do
          (define base (get-second (first powers)))
          (list base
                (fold-items
                  (function (largest power)
                    (if (and (= (get-second power) base) (> (- (get-third power)) largest))
                        (- (get-third power))
                        largest))
                  0
                  powers))))))

(define list-term-factors
  (function (term) (if (is-call-to '* term) (rest term) (list term))))

; ---- Polynomials ----

; 3 + a*x^2 -> (3 0 a), from the power 0 up. nothing when formula is not a polynomial of x.
(define list-polynomial-coefficients
  (function (formula x)
    (define pairs '())
    (define terms (list-terms (math:expand formula)))
    (while (not (is-empty terms))
      (define power 0)
      (define others '())
      (define factors (list-term-factors (first terms)))
      (while (not (is-empty factors))
        (define factor (first factors))
        (if (= factor x) (set power (+ power 1))
        (if (and (is-call-to '^ factor) (= (get-second factor) x) (is-integer (get-third factor))
                 (> (get-third factor) 0) (<= (get-third factor) maximum-degree))
            (set power (+ power (get-third factor)))
        (if (contains-variable factor x) (return nothing)
            (set others (prepend factor others)))))
        (set factors (rest factors)))
      (set pairs (prepend (list power (build-product others)) pairs))
      (set terms (rest terms)))
    (define degree (fold-items (function (top pair) (if (> (first pair) top) (first pair) top)) 0 pairs))
    (define coefficients '())
    (while (>= degree 0)
      (define power degree)
      (set coefficients
        (prepend
          (build-sum
            (map-items get-second (keep-items (function (pair) (= (first pair) power)) pairs)))
          coefficients))
      (set degree (- degree 1)))
    coefficients))

; (1 2 0 0) -> (1 2)
(define drop-high-zeros
  (function (coefficients)
    (define reversed (reverse-items coefficients))
    (while (and (not (is-empty reversed)) (is-zero (math:simplify (first reversed))))
      (set reversed (rest reversed)))
    (reverse-items reversed)))

; Coefficients from the power 0 up.
(define solve-polynomial
  (function (coefficients)
    (set coefficients (drop-high-zeros coefficients))
    (define degree (- (count-items coefficients) 1))
    (if (= degree -1) (fail "every value solves this equation"))
    (if (= degree 0) (return '()))
    ; With no constant term, 0 is a root: x^3 - x -> x*(x^2 - 1).
    (if (is-zero (math:simplify (first coefficients)))
        (return (merge-roots (list 0) (solve-polynomial (rest coefficients)))))
    (define step (find-power-step coefficients))
    (if (> step 1) (return (solve-polynomial-of-power coefficients step)))
    (if (= degree 1)
        (return (list (math:simplify (divide (subtract 0 (first coefficients)) (get-second coefficients))))))
    (if (= degree 2)
        (return (solve-quadratic (get-third coefficients) (get-second coefficients) (first coefficients))))
    (define root (find-rational-root coefficients))
    (if (not (= root nothing))
        (return (merge-roots (list root) (solve-polynomial (divide-by-root coefficients root)))))
    (find-numeric-roots coefficients)))

; a*x^2 + b*x + c
(define solve-quadratic
  (function (a b c)
    (define discriminant
      (math:simplify (math:expand (subtract (multiply b b) (multiply 4 (multiply a c))))))
    (define double-a (multiply 2 a))
    (if (is-zero discriminant)
        (list (math:simplify (divide (subtract 0 b) double-a)))
        (do
          (define root (math:sqrt discriminant))
          (merge-roots '()
            (list (math:simplify (divide (subtract (subtract 0 b) root) double-a))
                  (math:simplify (divide (add (subtract 0 b) root) double-a))))))))

; The gcd of the powers that have a coefficient: x^6 - 2x^3 + 1 -> 3.
(define find-power-step
  (function (coefficients)
    (define step 0)
    (define power 0)
    (while (not (is-empty coefficients))
      (if (not (is-zero (math:simplify (first coefficients))))
          (set step (discrete-math 'gcd step power)))
      (set coefficients (rest coefficients))
      (set power (+ power 1)))
    step))

; x^6 - 2x^3 + 1, step 3: the roots u of u^2 - 2u + 1, then x^3 = u.
(define solve-polynomial-of-power
  (function (coefficients step)
    (define reduced '())
    (define power 0)
    (while (not (is-empty coefficients))
      (if (= (- power (* step (floor (/ power step)))) 0)
          (set reduced (prepend (first coefficients) reduced)))
      (set coefficients (rest coefficients))
      (set power (+ power 1)))
    (fold-items
      (function (roots value) (merge-roots roots (list-nth-roots value step)))
      '()
      (solve-polynomial (reverse-items reduced)))))

; The n values of x with x^n = value.
(define list-nth-roots
  (function (value n)
    (if (is-zero value) (return (list 0)))
    (if (= n 2)
        (do (define root (math:sqrt value))
            (return (list (math:simplify (subtract 0 root)) root))))
    (define parts (split-complex value))
    (define is-real-number (and (not (= parts nothing)) (is-number (first parts)) (= (get-second parts) 0)))
    ; One root, then the others turn around it by 2π/n.
    (define principal
      (if (and is-real-number (< value 0))
          (if (is-integer (/ (+ n 1) 2))
              (subtract 0 (raise (- value) (/ 1 n)))
              (multiply (raise (- value) (/ 1 n)) (build-turn (/ 1 n))))
          (raise value (/ 1 n))))
    (define roots '())
    (define k 0)
    (while (< k n)
      (set roots (join-lists roots (list (math:simplify (math:expand (multiply principal (build-turn (/ (* 2 k) n))))))))
      (set k (+ k 1)))
    roots))

; cos(fraction*π) + i*sin(fraction*π)
(define build-turn
  (function (fraction)
    (define angle (multiply fraction 'π))
    (build-complex-number (math:cos angle) (math:sin angle))))

(define are-exact-rationals
  (function (values)
    (not (has-item
           (function (value) (not (and (is-number value) (not (is-approximate value)))))
           values))))

; A root p/q, with p a divisor of the constant term and q one of the highest coefficient.
(define find-rational-root
  (function (coefficients)
    (set coefficients (map-items math:simplify coefficients))
    (if (not (are-exact-rationals coefficients)) (return nothing))
    (define scale (fold-items (function (total c) (discrete-math 'lcm total (get-denominator c))) 1 coefficients))
    (define whole (map-items (function (c) (* c scale)) coefficients))
    (define constant (get-size (first whole)))
    (define leading (get-size (first (reverse-items whole))))
    (if (or (> constant maximum-rational-root-search) (> leading maximum-rational-root-search))
        (return nothing))
    (define tops (list-divisors constant))
    (define bottoms (list-divisors leading))
    (while (not (is-empty tops))
      (define tried bottoms)
      (while (not (is-empty tried))
        (define candidate (/ (first tops) (first tried)))
        (if (= (evaluate-polynomial whole candidate) 0) (return candidate))
        (if (= (evaluate-polynomial whole (- candidate)) 0) (return (- candidate)))
        (set tried (rest tried)))
      (set tops (rest tops)))
    nothing))

; Horner's rule, on numbers. Coefficients from the power 0 up.
(define evaluate-polynomial
  (function (coefficients x)
    (fold-items (function (total c) (+ (* total x) c)) 0 (reverse-items coefficients))))

; The coefficients of p(x)/(x - root), from the power 0 up.
(define divide-by-root
  (function (coefficients root)
    (define high-first (reverse-items coefficients))
    (define carried (first high-first))
    (define quotient (list carried))
    (set high-first (rest high-first))
    (while (> (count-items high-first) 1)
      (set carried (+ (first high-first) (* carried root)))
      (set quotient (prepend carried quotient))
      (set high-first (rest high-first)))
    quotient))

; Numeric roots, when every coefficient is a number.
(define find-numeric-roots
  (function (coefficients)
    (define parts
      (map-items
        (function (c)
          (define split (split-complex (approximate-formula (math:simplify c) 17)))
          (if (or (= split nothing) (not (is-number (first split))) (not (is-number (get-second split))))
              (fail "solve finds no exact roots for this polynomial of degree"
                    (- (count-items coefficients) 1) "and its coefficients are not numbers"))
          split)
        (reverse-items coefficients)))
    (map-items
      (function (root) (build-complex-number (first root) (get-second root)))
      (polynomial-roots (map-items first parts) (map-items get-second parts)))))

; ---- Undoing ----

; The x with left = right, where right has no x.
(define solve-by-undoing
  (function (left right x)
    (if (= left x) (return (list right)))
    (define operands (if (is-list left) (rest left) '()))
    (define with-x (keep-items (function (part) (contains-variable part x)) operands))
    (define without-x (keep-items (function (part) (not (contains-variable part x))) operands))
    (if (is-call-to '+ left)
        (return
          (if (is-empty without-x)
              (solve-by-substitution (subtract left right) x)
              (solve-by-undoing (build-sum with-x) (subtract right (build-sum without-x)) x))))
    (if (is-call-to '* left)
        (return
          (if (not (is-empty without-x))
              (solve-by-undoing (build-product with-x) (divide right (build-product without-x)) x)
          ; a*b = 0 when a = 0 or b = 0
          (if (is-zero right)
              (fold-items
                (function (roots factor) (merge-roots roots (solve-formula factor x)))
                '()
                with-x)
              (solve-by-substitution (subtract left right) x)))))
    (if (is-call-to '^ left)
        (return (solve-power-by-undoing (get-second left) (get-third left) right x)))
    (if (is-call-to 'exp left)
        (return (if (is-zero right) '() (solve-by-undoing (get-second left) (math:ln right) x))))
    ; sqrt(u) = r: u = r^2. solve-formula drops r when it is negative.
    (if (is-call-to 'sqrt left)
        (return (solve-by-undoing (get-second left) (multiply right right) x)))
    (if (is-call-to 'ln left)
        (return (solve-by-undoing (get-second left) (math:exp right) x)))
    (if (is-call-to 'abs left)
        (return
          (merge-roots (solve-by-undoing (get-second left) right x)
                       (solve-by-undoing (get-second left) (subtract 0 right) x))))
    (solve-by-substitution (subtract left right) x)))

; base^exponent = right
(define solve-power-by-undoing
  (function (base exponent right x)
    (if (contains-variable exponent x)
        (if (contains-variable base x)
            (solve-by-substitution (subtract (build-power base exponent) right) x)
        (if (is-zero right) '()
            (solve-by-undoing exponent (build-logarithm right base) x)))
    (if (and (is-integer exponent) (> exponent 0))
        (fold-items
          (function (roots value) (merge-roots roots (solve-by-undoing base value x)))
          '()
          (list-nth-roots right exponent))
    (if (is-zero right) '()
    ; u^(p/q) = r: u = r^(q/p). solve-formula drops the roots of another branch.
        (solve-by-undoing base (raise right (divide 1 exponent)) x))))))

; ln(value)/ln(base), and a whole number when there is one: 8 and 2 -> 3, 1/9 and 3 -> -2.
(define build-logarithm
  (function (value base)
    (if (and (is-number value) (is-number base) (> value 0) (> base 0) (not (= base 1))
             (not (is-approximate value)) (not (is-approximate base)))
        (do
          (define flipped (if (< value 1) (/ 1 value) value))
          (define grown (if (< base 1) (/ 1 base) base))
          (define power 0)
          (define reached 1)
          (while (< reached flipped)
            (set reached (* reached grown))
            (set power (+ power 1)))
          (if (= reached flipped)
              (return (if (= (< value 1) (< base 1)) power (- power))))))
    (divide (math:ln value) (math:ln base))))

; ---- Substitution ----

; Solves a polynomial of one part of x, like exp(x)^2 - 3exp(x) + 2 or x - 3sqrt(x) + 2.
(define solve-by-substitution
  (function (formula x)
    (define hidden (math:make_hidden_unknown 0))
    (define candidates (list-solvable-parts formula x))
    (while (not (is-empty candidates))
      (define part (first candidates))
      (define replaced (math:expand (replace-power-of-part formula part hidden)))
      (if (not (contains-variable replaced x))
          (do
            (define coefficients (list-polynomial-coefficients replaced hidden))
            ; Degree 1 in part is what undoing already tried: sin(x) would loop.
            (if (and (not (= coefficients nothing))
                     (> (count-items (drop-high-zeros coefficients)) (if (= part x) 1 2)))
                (return
                  (fold-items
                    (function (roots value)
                      (merge-roots roots
                        (if (= part x) (list value) (solve-by-undoing part value x))))
                    '()
                    (solve-polynomial coefficients))))))
      (set candidates (rest candidates)))
    (fail "solve cannot isolate" (format-math x) "in" (format-math formula) "== 0")))

; The parts of x that formula is a polynomial of: exp(x)^2 + x -> (exp(x) x).
(define list-solvable-parts
  (function (formula x)
    (if (not (contains-variable formula x)) '()
    (if (or (is-call-to '+ formula) (is-call-to '* formula))
        (fold-items
          (function (parts operand) (merge-roots parts (list-solvable-parts operand x)))
          '()
          (rest formula))
    (if (and (is-call-to '^ formula) (is-integer (get-third formula)))
        (list-solvable-parts (get-second formula) x)
        (list formula))))))

; base^exponent, with exp(u) as (e u): any power of the same base becomes a power of part.
(define split-into-base-and-exponent
  (function (formula)
    (if (is-call-to 'exp formula) (list 'e (get-second formula))
    (if (is-call-to 'sqrt formula) (list (get-second formula) 1/2)
    (if (is-call-to '^ formula) (rest formula)
        (list formula 1))))))

; Each power of part's base that is a whole power of part becomes hidden^k:
; exp(2x) and exp(x) -> hidden^2 and hidden, x and sqrt(x) -> hidden^2 and hidden.
(define replace-power-of-part
  (function (formula part hidden)
    (if (= formula part) hidden
        (do
          (define part-pair (split-into-base-and-exponent part))
          (define pair (split-into-base-and-exponent formula))
          (define ratio
            (if (= (first pair) (first part-pair))
                (math:simplify (divide (get-second pair) (get-second part-pair)))
                nothing))
          (if (and (not (= ratio nothing)) (is-integer ratio) (> ratio 0))
              (build-power hidden ratio)
          (if (not (is-list formula)) formula
              (rebuild-formula (first formula)
                (map-items (function (operand) (replace-power-of-part operand part hidden))
                           (rest formula)))))))))

; ---- Systems ----

; Every solution, each a lisp list of (unknown value), unknowns solved first come last.
(define solve-system
  (function (formulas unknowns) (solve-system-guarded formulas unknowns '())))

; A pivot's leading coefficient may vanish. Keep that branch, and carry the
; nonzero guard through the other branch before evaluating any quotient.
(define solve-system-guarded
  (function (formulas unknowns guards)
    (set formulas (map-items (function (f) (math:simplify (math:expand f))) formulas))
    (set formulas (keep-items (function (f) (not (is-zero f))) formulas))
    (if (has-item is-clearly-nonzero formulas) (return '()))
    (if (has-item (function (g) (is-zero (math:simplify g))) guards) (return '()))
    (define choice (find-linear-unknown formulas unknowns))
    (if (= choice nothing)
        (do
          (define replaced (replace-with-linear-difference formulas unknowns))
          (if (not (= replaced nothing)) (return (solve-system-guarded replaced unknowns guards)))
          (set choice (find-any-unknown formulas unknowns))))
    (if (= choice nothing) (return (list '())))
    (define chosen (first choice))
    (define x (get-second choice))
    (define others (keep-items (function (f) (not (= f chosen))) formulas))
    (define remaining (keep-items (function (u) (not (= u x))) unknowns))
    (define cs (list-polynomial-coefficients chosen x))
    (if (and (not (= cs nothing)) (= (count-items cs) 2))
        (do
          (define b (get-second cs))
          (define c (first cs))
          (define numerator (subtract 0 c))
          (define singular
            (if (contains-any-variable b unknowns)
                (solve-system-guarded (join-lists (list b c) others) unknowns guards) '()))
          (define substitute (function (f) (substitute-polynomial-ratio f x numerator b)))
          (define regular
            (solve-system-guarded (map-items substitute others) remaining
              (prepend b (map-items substitute guards))))
          (return (merge-roots
            (map-items (function (assignments)
              (prepend (list x (math:simplify
                (divide (assign-values numerator assignments) (assign-values b assignments)))) assignments)) regular)
            singular))))
    ; A nonconstant leading coefficient in a higher-degree pivot can also vanish.
    ; Until conditional nonlinear roots are supported, report it rather than lose a branch.
    (if (and (not (= cs nothing)) (contains-any-variable (get-last-item cs) unknowns))
        (fail "solve needs a constant leading coefficient for a nonlinear system pivot; try eliminate"))
    (fold-items
      (function (solutions root)
        (define substitute (function (f) (math:simplify (math:expand (math:replace f x root)))))
        (join-lists solutions
          (map-items
            (function (assignments)
              (prepend (list x (math:simplify (assign-values root assignments))) assignments))
            (solve-system-guarded (map-items substitute others) remaining (map-items substitute guards)))))
      '()
      (solve-formula chosen x))))

; denominator^degree * p(numerator/denominator), without introducing division.
; Multiplication preserves the equation only on the guarded nonzero branch.
(define substitute-polynomial-ratio
  (function (p x numerator denominator)
    (define cs (list-polynomial-coefficients p x))
    (if (= cs nothing)
        (return (math:simplify (math:replace p x (divide numerator denominator)))))
    (define degree (- (count-items cs) 1))
    (define power 0)
    (define terms '())
    (while (not (is-empty cs))
      (set terms (prepend (multiply (first cs)
        (multiply (raise numerator power) (raise denominator (- degree power)))) terms))
      (set power (+ power 1))
      (set cs (rest cs)))
    (math:simplify (math:expand (build-sum terms)))))

; The first equation and unknown where the unknown appears linearly, or nothing.
(define find-linear-unknown
  (function (formulas unknowns)
    (while (not (is-empty formulas))
      (define present unknowns)
      (while (not (is-empty present))
        (if (is-linear-in (first formulas) (first present))
            (return (list (first formulas) (first present))))
        (set present (rest present)))
      (set formulas (rest formulas)))
    nothing))

(define is-linear-in
  (function (formula x)
    (if (not (contains-variable formula x)) false
        (do
          (define coefficients (list-polynomial-coefficients formula x))
          (and (not (= coefficients nothing)) (= (count-items (drop-high-zeros coefficients)) 2))))))

; The first equation with an unknown, and this unknown. nothing when no equation has one.
(define find-any-unknown
  (function (formulas unknowns)
    (while (not (is-empty formulas))
      (define formula (first formulas))
      (define present (keep-items (function (u) (contains-variable formula u)) unknowns))
      (if (not (is-empty present)) (return (list formula (first present))))
      (set formulas (rest formulas)))
    nothing))

(define contains-any-variable
  (function (formula names) (has-item (function (name) (contains-variable formula name)) names)))

; Two circles meet on a line: x^2 + y^2 == 4 minus (x - 1)^2 + y^2 == 4 is 2x - 1 == 0.
; Replaces one equation by its difference with another one, scaled so that their highest
; powers of an unknown cancel, when that leaves an unknown linear. nothing when none does.
(define replace-with-linear-difference
  (function (formulas unknowns)
    (define left formulas)
    (while (not (is-empty left))
      (define formula (first left))
      (define others (keep-items (function (other) (not (= other formula))) formulas))
      (define tried others)
      (while (not (is-empty tried))
        (define names unknowns)
        (while (not (is-empty names))
          (define difference (cancel-highest-power formula (first tried) (first names) unknowns))
          (if (not (= difference nothing)) (return (prepend difference others)))
          (set names (rest names)))
        (set tried (rest tried)))
      (set left (rest left)))
    nothing))

; left and right, scaled and subtracted, when some unknown is then linear with a coefficient
; that holds no unknown: dividing by one that can be 0 would lose solutions. Else nothing.
(define cancel-highest-power
  (function (left right x unknowns)
    (define find-lead
      (function (formula)
        (define coefficients (list-polynomial-coefficients formula x))
        (if (= coefficients nothing) (list 0 0)
            (do
              (define high-first (reverse-items (drop-high-zeros coefficients)))
              (if (is-empty high-first) (list 0 0) (list (- (count-items high-first) 1) (first high-first)))))))
    (define left-lead (find-lead left))
    (define right-lead (find-lead right))
    (if (or (< (first left-lead) 2) (not (= (first left-lead) (first right-lead)))
            (contains-any-variable (get-second left-lead) unknowns)
            (contains-any-variable (get-second right-lead) unknowns))
        (return nothing))
    (define difference
      (math:simplify (math:expand
        (subtract (multiply (get-second right-lead) left) (multiply (get-second left-lead) right)))))
    (if (has-item
          (function (u)
            (and (is-linear-in difference u)
                 (not (contains-any-variable (get-second (list-polynomial-coefficients difference u)) unknowns))))
          unknowns)
        difference nothing)))

(define assign-values
  (function (formula assignments)
    (fold-items
      (function (value pair) (math:replace value (first pair) (get-second pair)))
      formula
      assignments)))

; unknown == value for each unknown, in order. One the equations leave free is left out.
(define list-solution-equations
  (function (assignments unknowns)
    (build-list
      (fold-items
        (function (equations u)
          (define found (keep-items (function (pair) (= (first pair) u)) assignments))
          (if (is-empty found) equations
              (join-lists equations (list (list '== u (get-second (first found)))))))
        '()
        unknowns))))

(define solve-equations
  (function (equations unknowns)
    (define formulas (map-items convert-equation-to-formula (get-list-items equations)))
    (if (= unknowns nothing)
        (set unknowns
          (fold-items
            (function (found f) (merge-roots found (list-variables f)))
            '()
            formulas))
        (set unknowns
          (map-items expect-unknown
            (if (is-call-to '[] unknowns) (get-list-items unknowns) (list unknowns)))))
    (if (is-empty unknowns) (fail "solve needs equations with unknowns"))
    (build-list
      (map-items (function (assignments) (list-solution-equations assignments unknowns))
                 (solve-system formulas unknowns)))))

; ---- solve ----

(document 'solve "Algebra" "solve(equation, unknown)" "The values of unknown that make equation true, as a list. An inequality like x^2 < 4 gives a set of intervals. Also systems, and matrix*x = target."
  '(("equation" "like x^2 == 4. A formula alone means formula == 0. A list of equations is a system")
   ("unknown" "optional when the equation has one unknown. A list for a system. For a matrix: the target vector"))
  "unknown x; solve(x^2 - 5x + 6 == 0)")

(define math:solve
  (function (equation x)
    (if (is-matrix equation)
        (if (= x nothing)
            (fail "solve(matrix, target) needs a target, like solve([[1, 2], [3, 4]], [5, 6])")
            (return (solve-linear-matrix equation x))))
    (if (is-call-to '[] equation) (return (solve-equations equation x)))
    (if (or (is-order-comparison equation) (is-logic-call equation)) (return (solve-inequality equation x)))
    (define formula (convert-equation-to-formula equation))
    ; x/(x - 1) == 1/(x - 1) is already 1 == 0.
    (if (and (= x nothing) (is-empty (list-variables formula)))
        (return (if (= (math:simplify formula) 0)
                    (fail "every value solves this equation")
                    (build-list '()))))
    (set x (if (= x nothing) (find-only-unknown formula) (expect-unknown x)))
    (build-list (sort-real-roots (solve-formula formula x)))))

; Real number roots go from the smallest up. Other roots keep their order.
(define sort-real-roots
  (function (roots)
    (define values (map-items (function (root) (approximate-formula root 17)) roots))
    (if (has-item (function (value) (not (is-number value))) values) roots
        (map-items get-second
          (sort-items (function (left right) (< (first left) (first right)))
            (combine-items list values roots))))))
