; prove(statement): is a statement true for every value of its unknowns?
;
; prove moves everything to one side, multiplies every denominator out, and compares with 0.
; First come the fractions of polynomials that this needs, which elimination.lisp uses too.
;
; A fraction is (numerator ((factor power) ...)): its denominator stays a product of factors,
; because geometry divides by the same few formulas again and again.
;
; A root like sqrt(a + 1) counts as one more name r, with the relation r^2 = a + 1. So do
; sin(a) and cos(a), with cos(a)^2 = 1 - sin(a)^2.

(load "shapes.lisp")
(load "elimination.lisp")

; ---- Fractions ----

(define build-whole-fraction (function (polynomial) (list polynomial '())))

(define multiply-factors
  (function (factors)
    (fold-items
      (function (product pair) (multiply-sparse-polynomials product (raise-polynomial (first pair) (get-second pair))))
      one-polynomial
      factors)))

(define get-factor-power
  (function (factors factor)
    (define found (keep-items (function (pair) (= (rest (first pair)) (rest factor))) factors))
    (if (is-empty found) 0 (get-second (first found)))))

; Both lists of factors as one. combine joins the two powers of a factor that both have.
(define merge-factors
  (function (combine left right)
    (join-lists
      (map-items
        (function (pair) (list (first pair) (combine (get-second pair) (get-factor-power right (first pair)))))
        left)
      (keep-items (function (pair) (= (get-factor-power left (first pair)) 0)) right))))

(define add-fractions
  (function (left right)
    (define factors (merge-factors pick-larger-number (get-second left) (get-second right)))
    (define raise-numerator
      (function (fraction)
        (multiply-sparse-polynomials (first fraction)
          (multiply-factors
            (map-items
              (function (pair)
                (list (first pair) (- (get-second pair) (get-factor-power (get-second fraction) (first pair)))))
              factors)))))
    (list (add-sparse-polynomials (raise-numerator left) (raise-numerator right)) factors)))

(define multiply-fractions
  (function (left right)
    (list (multiply-sparse-polynomials (first left) (first right))
          (merge-factors + (get-second left) (get-second right)))))

(define negate-fraction
  (function (fraction) (list (scale-sparse-polynomial -1 (first fraction)) (get-second fraction))))

(define raise-fraction
  (function (fraction exponent)
    (if (< exponent 0) (raise-fraction (invert-fraction fraction) (- exponent))
        (list (raise-polynomial (first fraction) exponent)
              (if (= exponent 0) '()
                  (map-items (function (pair) (list (first pair) (* (get-second pair) exponent)))
                             (get-second fraction)))))))

; 3*a^2*(b + 1) -> (3 ((b + 1 1) (a 2))): a denominator, as a number and factors.
(define split-denominator
  (function (polynomial)
    (define factors '())
    (define content (if (< (get-leading-coefficient polynomial) 0) -1 1))
    (set content (* content (measure-content polynomial)))
    (set polynomial (make-primitive polynomial))
    (map-items
      (function (entry)
        (define weight (get-second entry))
        (define smallest
          (fold-items
            (function (least term)
              (define exponent (get-exponent (first term) weight))
              (if (< exponent least) exponent least))
            polynomial-base
            (rest polynomial)))
        (if (> smallest 0)
            (do
              (set factors (prepend (list (list 1 (list weight 1)) smallest) factors))
              (set polynomial
                (prepend (first polynomial) (shift-terms (rest polynomial) (- (* smallest weight)) 1))))))
      polynomial-names)
    (list content (if (is-constant polynomial) factors (prepend (list polynomial 1) factors)))))

; Every denominator factor met so far. prove names them in its answer.
(define cleared-factors '())

(define invert-fraction
  (function (fraction)
    (define reduced (reduce-fraction fraction))
    (if is-too-large (return (build-whole-fraction one-polynomial)))
    (if (is-zero-polynomial (first reduced)) (fail "division by zero"))
    (define parts (split-denominator (first reduced)))
    (set cleared-factors (join-lists (map-items first (get-second parts)) cleared-factors))
    (list (scale-sparse-polynomial (/ 1 (first parts)) (multiply-factors (get-second reduced)))
          (get-second parts))))

; ---- Roots, sines and cosines ----

; Uses the relations, from the newest name to the oldest: r^3 becomes r*(a + 1) when r^2 = a + 1.
(define reduce-fraction
  (function (fraction)
    (fold-items
      (function (current relation)
        (define weight (get-name-weight (first relation)))
        (define power (get-second relation))
        (if (< (measure-name-degree (first current) weight) power) current
            (do
              (define exponent 0)
              (define total (build-whole-fraction zero-polynomial))
              (define coefficients (reverse-items (list-name-coefficients (first current) weight)))
              (while (not (is-empty coefficients))
                (define whole (floor (/ exponent power)))
                (define left (- exponent (* whole power)))
                (if (not (is-zero-polynomial (first coefficients)))
                    (set total
                      (add-fractions total
                        (multiply-fractions
                          (raise-fraction (get-third relation) whole)
                          (build-whole-fraction
                            (multiply-sparse-polynomials (first coefficients)
                              (if (= left 0) one-polynomial (list left (list (* left weight) 1)))))))))
                (set exponent (+ exponent 1))
                (set coefficients (rest coefficients)))
              (list (first total) (merge-factors + (get-second total) (get-second current))))))
      fraction
      name-relations)))

(define add-relation
  (function (name power fraction)
    (if (not (has-item (function (relation) (= (first relation) name)) name-relations))
        (do
          (get-name-weight name)
          (set name-relations (prepend (list name power fraction) name-relations))))
    (build-whole-fraction (build-name name))))

; True when completing squares shows polynomial >= 0, like a^2 - 2a*b + b^2. c*x^2 + b*x + d is
; never negative when c > 0 and 4c*d - b^2 is never negative.
(define is-never-negative
  (function (polynomial)
    (if (is-constant polynomial)
        (return (or (is-zero-polynomial polynomial) (> (get-leading-coefficient polynomial) 0))))
    (define weight (get-second (first (list-polynomial-names polynomial))))
    (define coefficients (list-name-coefficients polynomial weight))
    (if (or (not (= (count-items coefficients) 3)) (not (is-constant (first coefficients)))
            (< (get-leading-coefficient (first coefficients)) 0))
        false
        (is-never-negative
          (subtract-polynomials
            (scale-sparse-polynomial (* 4 (get-leading-coefficient (first coefficients))) (get-third coefficients))
            (multiply-sparse-polynomials (get-second coefficients) (get-second coefficients)))))))

; Real for every value of its unknowns, so that sqrt(value^2) is abs(value).
(define is-surely-real
  (function (formula)
    (if (is-number formula) true
    (if (is-symbol formula) (not (= formula 'ⅈ))
    (if (is-call-to '^ formula)
        (and (is-number (get-third formula))
             (is-surely-real (get-second formula))
             (or (is-integer (get-third formula))
                 (is-never-negative
                   (first (reduce-fraction (convert-formula-to-fraction (get-second formula)))))))
    (if (contains-item '(+ * sin cos exp abs atan) (first formula))
        (not (has-item (function (part) (not (is-surely-real part))) (rest formula)))
        false))))))

; N -> (s f) with N = s^2*f, and f without repeated factors.
(define split-square-factor
  (function (polynomial)
    (define square one-polynomial)
    (while true
      (define once (drop-repeated-factors polynomial))
      (define repeated (drop-repeated-factors (divide-exactly polynomial once)))
      (if (is-constant repeated) (return (list square polynomial)))
      (set square (multiply-sparse-polynomials square repeated))
      (set polynomial (divide-exactly polynomial (multiply-sparse-polynomials repeated repeated))))))

(define build-absolute-fraction
  (function (polynomial)
    (define parts (split-denominator polynomial))
    (fold-items
      (function (total pair)
        (define factor (first pair))
        (define formula (convert-polynomial-to-formula factor))
        (define absolute
          (if (or (is-never-negative factor) (is-call-to 'abs formula) (and (is-call-to '^ formula) (= (get-third formula) 1/2)))
              (build-whole-fraction factor)
              (add-relation (list 'abs formula) 2
                (build-whole-fraction (multiply-sparse-polynomials factor factor)))))
        (multiply-fractions total (raise-fraction absolute (get-second pair))))
      (build-whole-fraction (build-constant (get-size (first parts))))
      (get-second parts))))

; base^(1/power), as a name. Equal roots must get the same name, so the squares inside a square
; root leave it: sqrt(4a^2*b/c^2) is 2*abs(a)*sqrt(b)/abs(c).
(define convert-root
  (function (base power)
    (if (is-number base)
        (return
          (add-relation (list '^ base (/ 1 power)) power (build-whole-fraction (build-constant base)))))
    (define fraction (reduce-fraction (convert-formula-to-fraction base)))
    (if (or is-too-large (is-zero-polynomial (first fraction))) (return fraction))
    (define content (measure-content (first fraction)))
    (define root (build-root content (/ 1 power)))
    (define outside (convert-formula-to-fraction root))
    (set fraction (list (scale-sparse-polynomial (/ 1 content) (first fraction)) (get-second fraction)))
    (if (and (= power 2) (is-surely-real base))
        (do
          (define odd
            (keep-items (function (pair) (not (is-integer (/ (get-second pair) 2)))) (get-second fraction)))
          (define parts
            (split-square-factor
              (multiply-sparse-polynomials (first fraction)
                (multiply-factors (map-items (function (pair) (list (first pair) 1)) odd)))))
          (set outside (multiply-fractions outside (build-absolute-fraction (first parts))))
          (map-items
            (function (pair)
              (set outside
                (multiply-fractions outside
                  (raise-fraction (build-absolute-fraction (first pair))
                                  (- (floor (/ (+ (get-second pair) 1) 2)))))))
            (get-second fraction))
          (set fraction (build-whole-fraction (get-second parts)))))
    (if (and (is-empty (get-second fraction)) (= (rest (first fraction)) (rest one-polynomial)))
        (return outside))
    (multiply-fractions outside
      (add-relation (list '^ (convert-fraction-to-formula fraction) (/ 1 power)) power fraction))))

; Collects what sin, cos and exp are called with: sin(a/2 + 3b) and cos(a) -> ((a 2) (b 1)).
(define collect-angle-divisors
  (function (found formula)
    (if (not (is-list formula)) found
        (do
          (if (contains-item '(sin cos exp) (first formula))
              (map-items
                (function (term)
                  (define pair (split-term term))
                  (define is-same-angle (function (entry) (= (first entry) (first pair))))
                  (define known (keep-items is-same-angle found))
                  (define divisor (if (is-empty known) 1 (get-second (first known))))
                  (set found
                    (prepend
                      (list (first pair) (discrete-math 'lcm divisor (get-denominator (get-second pair))))
                      (keep-items (function (entry) (not (is-same-angle entry))) found))))
                (list-terms (math:expand (get-second formula)))))
          (fold-items collect-angle-divisors found (rest formula))))))

(define maximum-angle-multiple 60)

; term -> (angle count), with term = count*angle and count a whole number.
(define split-angle
  (function (term)
    (define pair (split-term term))
    (define known (keep-items (function (entry) (= (first entry) (first pair))) angle-divisors))
    (define divisor
      (if (is-empty known) (get-denominator (get-second pair)) (get-second (first known))))
    (define count (* divisor (get-second pair)))
    (if (> (get-size count) maximum-angle-multiple) (do (report-too-large) (set count 1)))
    (list (build-product (list (/ 1 divisor) (first pair))) count)))

; The fractions (cosine sine) of one angle that is not split further.
(define convert-single-angle
  (function (angle)
    (if (and (not (= half-angle-unknown nothing)) (contains-variable angle half-angle-unknown))
        (do
          ; t = tan(angle/2) gives cos = (1 - t^2)/(1 + t^2) and sin = 2t/(1 + t^2).
          (define t (build-name (list 'half-angle angle)))
          (define squared (multiply-sparse-polynomials t t))
          (define bottom (list (list (add-sparse-polynomials squared one-polynomial) 1)))
          (list (list (subtract-polynomials one-polynomial squared) bottom)
                (list (scale-sparse-polynomial 2 t) bottom)))
        (do
          (define sine (build-name (list 'sin angle)))
          (define squared-cosine (subtract-polynomials one-polynomial (multiply-sparse-polynomials sine sine)))
          (list (add-relation (list 'cos angle) 2 (build-whole-fraction squared-cosine))
                (build-whole-fraction sine))))))

; The fractions (cosine sine) of one term of an angle.
(define convert-turn
  (function (term)
    (if (not (= (count-pis term) nothing))
        (return
          (map-items
            (function (name) (convert-formula-to-fraction (build-function-call name (list term))))
            '(cos sin))))
    (define pair (split-angle term))
    (define one (convert-single-angle (first pair)))
    (define turned one)
    (define left (- (get-size (get-second pair)) 1))
    (while (> left 0)
      (set turned (add-turns turned one))
      (set left (- left 1)))
    (if (< (get-second pair) 0)
        (list (first turned) (negate-fraction (get-second turned)))
        turned)))

; cos(a + b) = cos(a)cos(b) - sin(a)sin(b), and sin(a + b) = sin(a)cos(b) + cos(a)sin(b)
(define add-turns
  (function (a b)
    (list
      (add-fractions (multiply-fractions (first a) (first b))
                     (negate-fraction (multiply-fractions (get-second a) (get-second b))))
      (add-fractions (multiply-fractions (get-second a) (first b))
                     (multiply-fractions (first a) (get-second b))))))

(define convert-angle
  (function (angle)
    (define terms (list-terms (math:expand angle)))
    (fold-items
      (function (total term) (add-turns total (convert-turn term)))
      (convert-turn (first terms))
      (rest terms))))

; exp(2a + b) -> exp(a)^2*exp(b)
(define convert-exponential
  (function (exponent)
    (fold-items
      (function (total term)
        (define pair (split-angle term))
        (multiply-fractions total
          (raise-fraction (build-whole-fraction (build-name (list 'exp (first pair)))) (get-second pair))))
      (build-whole-fraction one-polynomial)
      (list-terms (math:expand exponent)))))

; ---- Formulas to fractions, and back ----

(define convert-formula-to-fraction
  (function (formula)
    (if is-too-large (return (build-whole-fraction one-polynomial)))
    (if (is-number formula) (return (build-whole-fraction (build-constant formula))))
    (if (= formula 'ⅈ) (return (add-relation 'ⅈ 2 (build-whole-fraction (build-constant -1)))))
    (if (is-symbol formula) (return (build-whole-fraction (build-name formula))))
    (define operation (first formula))
    (define argument (get-second formula))
    (if (= operation '+)
        (return
          (fold-items add-fractions (build-whole-fraction zero-polynomial)
                      (map-items convert-formula-to-fraction (rest formula)))))
    (if (= operation '*)
        (return
          (fold-items multiply-fractions (build-whole-fraction one-polynomial)
                      (map-items convert-formula-to-fraction (rest formula)))))
    (if (and (= operation '^) (is-number (get-third formula)))
        (do
          (define exponent (get-third formula))
          (if (>= (get-size exponent) polynomial-base)
              (do (report-too-large) (return (build-whole-fraction one-polynomial))))
          (return
            (raise-fraction
              (if (is-integer exponent) (convert-formula-to-fraction argument)
                  (convert-root argument (get-denominator exponent)))
              (get-numerator exponent)))))
    ; sin(π/7) has no shorter form, so it stays a name.
    (if (and (contains-item '(sin cos) operation) (= (count-pis argument) nothing))
        (do
          (define turn (convert-angle argument))
          (return (if (= operation 'cos) (first turn) (get-second turn)))))
    (if (= operation 'exp) (return (convert-exponential argument)))
    (if (and (= operation 'abs) (is-surely-real argument))
        (do
          (define inner (reduce-fraction (convert-formula-to-fraction argument)))
          (if (is-zero-polynomial (first inner)) (return inner))
          (return
            (fold-items
              (function (total pair)
                (multiply-fractions total
                  (raise-fraction (build-absolute-fraction (first pair)) (- (get-second pair)))))
              (build-absolute-fraction (first inner))
              (get-second inner)))))
    (build-whole-fraction (build-name formula))))

; Adds two by two: adding many terms one at a time walks the sum each time.
(define build-long-sum
  (function (formulas)
    (while (> (count-items formulas) 1)
      (define halved '())
      (while (> (count-items formulas) 1)
        (set halved (prepend (add-formulas (first formulas) (get-second formulas)) halved))
        (set formulas (rest (rest formulas))))
      (set formulas (join-lists formulas halved)))
    (if (is-empty formulas) 0 (first formulas))))

(define convert-polynomial-to-formula
  (function (polynomial)
    (build-long-sum
      (map-items
        (function (term)
          (build-product
            (prepend (get-second term)
              (map-items
                (function (entry) (build-power (first entry) (get-exponent (first term) (get-second entry))))
                polynomial-names))))
        (rest polynomial)))))

(define convert-fraction-to-formula
  (function (fraction)
    (fold-items
      (function (total pair)
        (build-product
          (list total (build-power (convert-polynomial-to-formula (first pair)) (- (get-second pair))))))
      (convert-polynomial-to-formula (first fraction))
      (get-second fraction))))

; Without a number that divides every term, and with a first term above 0.
(define build-tidy-formula
  (function (polynomial)
    (define formula (convert-polynomial-to-formula (make-primitive polynomial)))
    (if (= formula 0) 0
    (if (< (get-second (split-term (first (list-terms formula)))) 0) (multiply -1 formula) formula))))

; The numerator of left - right.
(define convert-equation-to-polynomial
  (function (equation)
    (first (reduce-fraction (convert-formula-to-fraction (convert-equation-to-formula equation))))))

; ---- Trying points ----
; A statement that fails at one point is false, and a point costs little. But points never prove.

(define maximum-tried-points 60)
(define wanted-valid-points 15)
; Roots have 45 digits, other functions only those of a float.
(define root-digits 45)
(define root-error 1/10000000000000000000000000000000000000000)
(define float-error 1/1000000000000)
; Errors round up to a multiple of this, which keeps their fractions short.
(define error-step 1/1000000000000000000000000000000000000000000000000000000000000)

; Always the same sequence, so that an answer never changes.
(define point-seed 1)
(define pick-whole-number
  (function (limit)
    (set point-seed (discrete-math 'mod (+ (* point-seed 48271) 11) 2147483647))
    (+ 1 (discrete-math 'mod (floor (/ point-seed 64)) limit))))

; Five kinds of values: sqrt(1 - u^2) and sqrt(u) also meet points where they exist, and
; sqrt((a + b)^2) == a + b also meets a point where every unknown is below 0.
(define pick-value
  (function (round)
    (define kind (discrete-math 'mod round 5))
    (define bottom (+ 1 (pick-whole-number 12)))
    (define value
      (if (< kind 2) (/ (pick-whole-number 97) bottom)
          (/ (pick-whole-number (- bottom 1)) bottom)))
    (if (or (= kind 4) (and (contains-item '(0 2) kind) (= (pick-whole-number 2) 1))) (- value) value)))

; A value here is (number error): the true value is at most error away. Exact values have error 0.
(define build-measured
  (function (number error)
    (list number (if (= error 0) 0 (* error-step (+ 1 (floor (/ error error-step))))))))

(define add-measured
  (function (a b) (build-measured (+ (first a) (first b)) (+ (get-second a) (get-second b)))))

(define multiply-measured
  (function (a b)
    (build-measured (* (first a) (first b))
      (+ (* (get-size (first a)) (get-second b)) (* (get-size (first b)) (get-second a))
         (* (get-second a) (get-second b))))))

; base^exponent, or nothing when it does not exist or is not real.
(define raise-measured
  (function (base exponent)
    (define number (first base))
    (define error (get-second base))
    (define size (get-size number))
    (if (and (= number 0) (= error 0)) (return (if (> exponent 0) base nothing)))
    (if (or (<= size (* 1000 error)) (> (get-size exponent) 100)) (return nothing))
    (if (is-integer exponent)
        (do
          (define power (fold-items multiply-measured (list 1 0) (make-row-of (get-size exponent) base)))
          (if (> exponent 0) (return power))
          (define power-size (get-size (first power)))
          (if (<= power-size (* 2 (get-second power))) (return nothing))
          (return
            (build-measured (/ 1 (first power))
              (/ (get-second power) (* power-size (- power-size (get-second power))))))))
    (if (< number 0) (return nothing))
    (define exact (if (= error 0) (build-power number exponent) nothing))
    (if (is-number exact) (return (list exact 0)))
    (define result (approximate-formula (list '^ number exponent) root-digits))
    (if (not (is-number result)) (return nothing))
    (build-measured result
      (* (get-size result)
         (+ (if (= exponent 1/2) root-error float-error)
            (* 2 (get-size exponent) (/ error (- size error))))))))

(define call-measured-function
  (function (name argument)
    (define number (first argument))
    (define error (get-second argument))
    (if (= name 'abs) (return (list (get-size number) error)))
    (if (or (not (contains-item '(sin cos exp ln atan) name)) (> error 1/1000) (> (get-size number) 60)
            (and (= name 'ln) (<= number (* 1000 error))))
        (return nothing))
    (define exact (if (= error 0) (build-function-call name (list number)) nothing))
    (if (is-number exact) (return (list exact 0)))
    (define result (approximate-formula (list name number) root-digits))
    (if (not (is-number result)) (return nothing))
    (define scale (+ 1 (get-size result)))
    (build-measured result
      (+ (* scale float-error)
         (if (= name 'exp) (* 2 scale error)
         (if (= name 'ln) (* 2 (/ error number))
             error))))))

; The measured value of formula where each unknown has the value of its (unknown value) pair.
; nothing when it does not exist there, or is not real.
(define evaluate-at-values
  (function (formula pairs)
    (if (is-number formula) (return (list formula 0)))
    (if (is-unknown formula)
        (return (list (get-second (first (keep-items (function (pair) (= (first pair) formula)) pairs))) 0)))
    (if (is-pi formula) (return (list (approximate-formula formula root-digits) root-error)))
    (if (not (is-list formula)) (return nothing))
    (define values '())
    (define operands (rest formula))
    (while (not (is-empty operands))
      (define value (evaluate-at-values (first operands) pairs))
      (if (= value nothing) (return nothing))
      (set values (prepend value values))
      (set operands (rest operands)))
    (set values (reverse-items values))
    (define operation (first formula))
    (if (= operation '+) (fold-items add-measured (list 0 0) values)
    (if (= operation '*) (fold-items multiply-measured (list 1 0) values)
    (if (not (= operation '^)) (call-measured-function operation (first values))
    (if (= (get-second (get-second values)) 0)
        (raise-measured (first values) (first (get-second values)))
        nothing))))))

(define is-clearly-not-zero
  (function (measured) (> (get-size (first measured)) (* 1000 (get-second measured)))))

; How many valid points give 0, or false as soon as one clearly does not.
(define count-points-where-zero
  (function (formula conditions)
    (define names (list-variables formula))
    (map-items
      (function (condition)
        (set names (merge-roots names (list-variables (first condition)))))
      conditions)
    (define valid 0)
    (define round 0)
    (set point-seed 1)
    (while (and (< round maximum-tried-points) (< valid wanted-valid-points))
      (define current round)
      (define pairs (map-items (function (name) (list name (pick-value current))) names))
      (define is-valid
        (not (has-item
               (function (condition)
                 (define value (evaluate-at-values (first condition) pairs))
                 (if (= value nothing) true (not (is-clearly-not-zero value))))
               conditions)))
      (define value (if is-valid (evaluate-at-values formula pairs) nothing))
      ; With a large error, "nearly 0" says nothing.
      (if (and (not (= value nothing)) (< (get-second value) 1/1000000))
          (do
            (if (is-clearly-not-zero value) (return false))
            (set valid (+ valid 1))))
      (set round (+ round 1)))
    valid))

; ---- Conditions ----

; abs(a) is 0 where a is, and sqrt(a) too.
(define open-root-factor
  (function (factor)
    (define relations
      (keep-items
        (function (relation)
          (and (is-list (first relation)) (contains-item '(^ abs) (first (first relation)))
               (= (rest factor) (rest (build-name (first relation))))))
        name-relations))
    (if (is-empty relations) factor
        (open-root-factor (drop-repeated-factors (first (get-third (first relations))))))))

; a^2 + 2b^2 + 1 is never 0: only even powers, positive numbers, and a number alone.
(define is-always-positive
  (function (polynomial)
    (and (= (first (first (reverse-items polynomial))) 0)
         (not (has-item
                (function (term)
                  (or (< (get-second term) 0)
                      (has-item
                        (function (entry) (not (is-integer (/ (get-exponent (first term) (get-second entry)) 2))))
                        polynomial-names)))
                (rest polynomial))))))

; exp(a) on its own is never 0.
(define is-exponential
  (function (polynomial)
    (has-item
      (function (entry)
        (and (is-call-to 'exp (first entry)) (= (rest polynomial) (rest (build-name (first entry))))))
      polynomial-names)))

; The factors of denominators that can be 0 and that no known condition already excludes.
(define list-unexplained-factors
  (function (factors conditions)
    (define known
      (map-items
        (function (condition)
          (define fraction (convert-formula-to-fraction (first condition)))
          (drop-repeated-factors
            (multiply-sparse-polynomials (first (reduce-fraction fraction)) (multiply-factors (get-second fraction)))))
        conditions))
    (merge-polynomials
      (keep-items
        (function (factor)
          (not (or (is-constant factor) (is-always-positive factor) (is-exponential factor)
                   (has-item (function (other) (not (= (divide-exactly other factor) nothing))) known))))
        (map-items
          (function (factor)
            (fold-items
              (function (left other)
                (if (is-constant other) left
                    (do
                      (define quotient (divide-exactly left other))
                      (if (= quotient nothing) left quotient))))
              (drop-repeated-factors (open-root-factor factor))
              known))
          factors)))))

; ---- prove ----

; A statement -> the formulas that must be 0. nothing when it is plainly false.
(define list-statement-formulas
  (function (statement)
    (if (= statement true) (return '()))
    (if (= statement false) (return nothing))
    (define parts
      (if (is-math-list statement) (map-items list-statement-formulas (rest statement))
      (if (not (is-call-to '== statement))
          (fail "prove needs an equation written with ==, or a test like collinear(p, q, r), got"
                (format-math statement))
      (if (is-math-list (get-second statement))
          (map-items list-statement-formulas
            (combine-items (function (left right) (list '== left right))
              (rest (get-second statement)) (rest (get-third statement))))
          (list (list (subtract (get-second statement) (get-third statement))))))))
    (if (contains-item parts nothing) nothing (fold-items join-lists '() parts))))

; true, false when a formula without roots or functions is not 0, or nothing.
(define decide-zero-formula
  (function (formula)
    (define numerator (first (reduce-fraction (convert-formula-to-fraction formula))))
    (if is-too-large nothing
    (if (is-zero-polynomial numerator) true
    (if (has-item (function (entry) (is-list (first entry))) (list-polynomial-names numerator)) nothing
        false)))))

; The same value over one denominator. Much faster than simplify on long formulas, like the
; distance to a circumcenter with six unknowns. The formula itself when even that is too large.
(define tidy-long-formula
  (function (formula)
    (start-polynomials (list formula))
    (set stops-when-too-large false)
    (define fraction (reduce-fraction (convert-formula-to-fraction formula)))
    (if is-too-large formula (convert-fraction-to-formula fraction))))

; left == right with the conditions of both sides, before anything compares them.
(define build-statement
  (function (left right)
    (if (and (is-formula left) (is-formula right) (not (are-numbers left right)))
        (note-conditions (list '== left right) (list left right) '())
    (if (or (is-logic-call left) (is-logic-call right)) (build-equivalence left right)
        (equate left right)))))

(document 'prove "Geometry" "prove(statement)" "Is the statement true for every value of its unknowns? Answers true, false, or the conditions under which it is true."
  '(("statement" "an equation written with ==, a test like collinear(p, q, r), a logic formula like p or not p, or a list of them"))
  "unknown a, b, c, d, e, f; p = [a, b]; q = [c, d]; r = [e, f]; prove(are_parallel(line(midpoint(p, q), midpoint(p, r)), line(q, r)))")

(define math:prove
  (function (statement)
    (if (is-logic-call statement) (return (is-always-true statement)))
    (define conditions (find-conditions statement))
    (define formulas (list-statement-formulas statement))
    (if (= formulas nothing) (return false))
    (define counts (map-items (function (formula) (count-points-where-zero formula conditions)) formulas))
    (if (contains-item counts false) (return false))
    (start-polynomials (join-lists formulas (map-items first conditions)))
    (set stops-when-too-large false)
    (set cleared-factors '())
    (define answers (map-items decide-zero-formula formulas))
    (if (contains-item answers false) (return false))
    (if (contains-item answers nothing)
        (return
          (if (contains-item counts 0) "undecided: no point could be tried"
              "undecided: it holds at every point that was tried")))
    (define texts
      (join-lists (map-items get-second conditions)
        (map-items
          (function (factor) (join-texts (format-math (build-tidy-formula factor)) " is not 0"))
          (list-unexplained-factors cleared-factors conditions))))
    (if (is-empty texts) true
        (fold-items (function (text next) (join-texts text " and " next))
                    (join-texts "true, when " (first texts))
                    (rest texts)))))
