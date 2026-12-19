; Builds expressions in one standard form, so equal formulas usually become equal lists.
;
;   sum      (+ term term...)          sorted, like terms merged
;   product  (* number factor...)      sorted, equal bases merged, the number is left out if 1
;   power    (^ base exponent)
;   call     (sin x)
;
; Subtraction and division disappear: a-b is (+ a (* -1 b)), and a/b is (* a (^ b -1)).
; The functions below expect arguments that are already in this form.
;
; Like most algebra systems, this treats x/x as 1 and 0/x as 0, which assumes x is not 0.

(load "lists.lisp")

(define is-call-to
  (function (name expression)
    (and (is-list expression) (= (first expression) name))))

(define is-integer
  (function (expression)
    (and (is-number expression) (= (get-denominator expression) 1))))

; ---- Constants ----

; pi is the symbol π, so a program can still use the name pi for something else. e is (exp 1).
(define is-pi (function (expression) (= expression 'π)))

; ⅈ is the imaginary unit, see complex.lisp.
(define is-unknown
  (function (expression)
    (and (is-symbol expression) (not (is-pi expression)) (not (= expression 'ⅈ)) (not (= expression '∞)))))

; 2*pi -> 2, and 0 -> 0. Returns nothing for other formulas.
(define count-pis
  (function (expression)
    (if (= expression 0) 0
        (do
          (define pair (split-term expression))
          (if (is-pi (first pair)) (get-second pair) nothing)))))

; ---- Order of terms and factors ----

(define get-degree
  (function (expression)
    (if (is-unknown expression) 1
    (if (and (is-call-to '^ expression) (is-number (get-third expression)))
        (* (get-third expression) (get-degree (get-second expression)))
    (if (is-call-to '* expression)
        (fold-items (function (total factor) (+ total (get-degree factor))) 0 (rest expression))
    (if (is-call-to '+ expression)
        (get-degree (get-second expression))
        0))))))

; Compares the factors of two terms, which are 1 for a plain number. Highest degree first,
; and plain numbers after the other terms of degree 0.
(define are-factors-before
  (function (left right)
    (define left-degree (get-degree left))
    (define right-degree (get-degree right))
    (if (not (= left-degree right-degree)) (> left-degree right-degree)
    (if (or (= left 1) (= right 1))
        ; a + b*i: a number comes before a term with i
        (if (and (= left 1) (contains-imaginary right)) true (not (= left 1)))
        (< (format-value left) (format-value right))))))

; pi first, then variables: pi*x*sin(x).
(define is-factor-before
  (function (left right)
    (define left-base (first (split-power left)))
    (define right-base (first (split-power right)))
    (if (not (= (is-pi left-base) (is-pi right-base))) (is-pi left-base)
    (if (not (= (is-symbol left-base) (is-symbol right-base)))
        (is-symbol left-base)
        (< (format-value left-base) (format-value right-base))))))

; ---- Merging ----

; ((+ a b) c) -> (a b c), for the given operator.
(define flatten-calls
  (function (operator expressions)
    (reverse-items
      (fold-items
        (function (flat expression)
          (if (is-call-to operator expression)
              (join-lists (reverse-items (rest expression)) flat)
              (prepend expression flat)))
        '()
        expressions))))

; Each pair is (key amount). Adds up the amounts of equal keys.
(define merge-pairs
  (function (add-amounts pairs)
    (fold-items
      (function (merged pair)
        (define key (first pair))
        (if (has-item (function (other) (= (first other) key)) merged)
            (map-items
              (function (other)
                (if (= (first other) key)
                    (list key (add-amounts (get-second other) (get-second pair)))
                    other))
              merged)
            (join-lists merged (list pair))))
      '()
      pairs)))

; (+) -> 0 and (+ a) -> a. The empty value is 0 for a sum and 1 for a product.
(define build-operation
  (function (operator empty-value arguments)
    (if (is-empty arguments) empty-value
    (if (is-empty (rest arguments)) (first arguments)
        (prepend operator arguments)))))

; ---- Sums ----

; 3*x*y -> ((* x y) 3), and 5 -> (1 5)
(define split-term
  (function (term)
    (if (is-number term) (list 1 term)
    (if (and (is-call-to '* term) (is-number (get-second term)))
        (list (build-operation '* 1 (rest (rest term))) (get-second term))
        (list term 1)))))

(define join-term
  (function (pair)
    (define factors (first pair))
    (define coefficient (get-second pair))
    (if (= factors 1) coefficient
    (if (= coefficient 1) factors
    (if (is-call-to '* factors) (prepend '* (prepend coefficient (rest factors)))
        (list '* coefficient factors))))))

(define list-terms
  (function (formula)
    (if (is-call-to '+ formula) (rest formula)
    (if (= formula 0) '()
        (list formula)))))

; Both sides are sorted, so one pass merges them.
(define add-formulas
  (function (left right)
    (define left-terms (list-terms left))
    (define right-terms (list-terms right))
    (define merged '())
    (while (and (not (is-empty left-terms)) (not (is-empty right-terms)))
      (define left-pair (split-term (first left-terms)))
      (define right-pair (split-term (first right-terms)))
      (if (= (first left-pair) (first right-pair))
          (do
            (define coefficient (+ (get-second left-pair) (get-second right-pair)))
            (if (not (= coefficient 0))
                (set merged (prepend (join-term (list (first left-pair) coefficient)) merged)))
            (set left-terms (rest left-terms))
            (set right-terms (rest right-terms)))
      (if (are-factors-before (first left-pair) (first right-pair))
          (do (set merged (prepend (first left-terms) merged))
              (set left-terms (rest left-terms)))
          (do (set merged (prepend (first right-terms) merged))
              (set right-terms (rest right-terms))))))
    (build-operation '+ 0
      (join-lists (reverse-items merged) (join-lists left-terms right-terms)))))

(define build-sum
  (function (terms) (fold-items add-formulas 0 terms)))

; ---- Products ----

; x^2 -> (x 2), and x -> (x 1)
(define split-power
  (function (factor)
    (if (is-call-to '^ factor) (rest factor) (list factor 1))))

; Same, but exp(u) -> (exp u), so that exp(u)*exp(v) merges like powers do.
(define split-any-power
  (function (factor)
    (if (is-call-to 'exp factor) factor (split-power factor))))

(define raise-pair
  (function (pair)
    (if (= (first pair) 'exp)
        (build-function-call 'exp (rest pair))
        (build-power (first pair) (get-second pair)))))

(define build-product
  (function (factors)
    (define flat (flatten-calls '* factors))
    (define coefficient (fold-items * 1 (keep-items is-number flat)))
    (define pairs
      (merge-pairs
        (function (left right) (build-sum (list left right)))
        (map-items split-any-power
          (keep-items (function (factor) (not (is-number factor))) flat))))
    (define powers (map-items raise-pair pairs))
    (if (= coefficient 0) 0
    ; Merging can create a new number or base, like 2^(1/2) * 2^(1/2). Then merge again.
    (if (not (= (map-items split-any-power powers) pairs))
        (build-product (prepend coefficient powers))
    (if (and (= (count-items powers) 1) (is-call-to '+ (first powers)))
        (distribute-number coefficient (first powers))
        (join-term
          (list (build-operation '* 1 (sort-items is-factor-before powers)) coefficient)))))))

; 2*(x+1) -> 2*x + 2
(define distribute-number
  (function (number sum)
    (build-sum
      (map-items (function (term) (build-product (list number term))) (rest sum)))))

; ---- Powers ----

; Larger powers of a number stay as they are, like 2^100000.
(define maximum-computed-exponent 10000)

(define raise-number
  (function (base exponent)
    (if (= exponent 0) 1
    (if (< exponent 0) (/ 1 (raise-number base (- exponent)))
    (if (is-integer (/ exponent 2)) (raise-number (* base base) (/ exponent 2))
        (* base (raise-number base (- exponent 1))))))))

(define build-power
  (function (base exponent)
    (if (= exponent 0) 1
    (if (or (= exponent 1) (= base 1)) base
    ; i^n cycles through i, -1, -i, 1
    (if (and (= base 'ⅈ) (is-integer exponent))
        (get-second (first (keep-items (function (pair) (= (first pair) (- exponent (* 4 (floor (/ exponent 4))))))
                                       i-powers)))
    ; e^x -> exp(x). The base is a positive number, so every exponent works.
    (if (and (is-call-to 'exp base) (is-number (get-second base)))
        (build-function-call 'exp (list (build-product (list (get-second base) exponent))))
    (if (and (= base 0) (is-number exponent))
        (if (< exponent 0) (fail "division by zero") 0)
    (if (not (is-integer exponent)) (build-fractional-power base exponent)
    (if (and (is-number base)
             (<= exponent maximum-computed-exponent)
             (>= exponent (- maximum-computed-exponent)))
        (raise-number base exponent)
    (if (is-call-to '^ base)
        (build-power (get-second base) (build-product (list (get-third base) exponent)))
    (if (is-call-to 'exp base)
        (build-function-call 'exp (list (build-product (list (get-second base) exponent))))
    (if (is-call-to '* base)
        (build-product
          (map-items (function (factor) (build-power factor exponent)) (rest base)))
        (list '^ base exponent)))))))))))))

(define i-powers (list (list 0 1) (list 1 'ⅈ) (list 2 -1) (list 3 (list '* -1 'ⅈ))))

; (x^2)^(1/2) is not x when x is negative, so only positive numbers leave the base.
(define build-fractional-power
  (function (base exponent)
    (if (or (not (is-number exponent)) (> (get-size exponent) maximum-computed-exponent))
        (list '^ base exponent)
    (if (is-number base) (build-root base exponent)
    (if (and (is-call-to '* base)
             (is-number (get-second base))
             (not (= (get-size (get-second base)) 1)))
        (do
          (define size (get-size (get-second base)))
          (build-product
            (list (build-root size exponent)
                  (build-power (build-product (list (/ 1 size) base)) exponent))))
        (list '^ base exponent))))))

(define get-size
  (function (number) (if (< number 0) (- number) number)))

; ---- Roots of numbers: 8^(1/2) -> 2 * 2^(1/2) ----

; Splits the base into primes, and keeps only exponents between 0 and 1. Each root then has a
; single form, so equal ones merge.
(define build-root
  (function (base exponent)
    (define coefficient 1)
    (define roots '())
    (define add-factor
      (function (factor count)
        (define total (* count exponent))
        (define whole (floor total))
        (set coefficient (* coefficient (raise-number factor whole)))
        (if (not (= total whole))
            ; (-1)^(1/2) is i
            (set roots (prepend (if (and (= factor -1) (= (- total whole) 1/2))
                                    'ⅈ
                                    (list '^ factor (- total whole)))
                                roots)))))
    (if (< base 0) (add-factor -1 1))
    (define size (get-size base))
    (map-items
      (function (pair) (add-factor (first pair) (get-second pair)))
      (join-lists
        (list-prime-factors (get-numerator size))
        (map-items
          (function (pair) (list (first pair) (- (get-second pair))))
          (list-prime-factors (get-denominator size)))))
    (if (and (= coefficient 1) (= (count-items roots) 1))
        (first roots)
        (build-product (prepend coefficient roots)))))

(define maximum-tested-factor 1000)

; 12 -> ((2 2) (3 1)). What remains after the largest tested factor counts as a prime.
(define list-prime-factors
  (function (number)
    (define pairs '())
    (define factor 2)
    (while (and (<= (* factor factor) number) (<= factor maximum-tested-factor))
      (define count 0)
      (while (is-integer (/ number factor))
        (set number (/ number factor))
        (set count (+ count 1)))
      (if (> count 0) (set pairs (prepend (list factor count) pairs)))
      (set factor (+ factor 1)))
    (if (= number 1) pairs (prepend (list number 1) pairs))))

; ---- Calls ----

; sin, cos, exp, ln, sqrt, abs, atan, or one of functions.lisp
(define build-function-call
  (function (name arguments)
    (define argument (first arguments))
    (if (contains-item special-function-names name) (return (build-special-call name argument)))
    ; sin(asin(u)) is u, and cos(asin(u)) is sqrt(1 - u^2)
    (if (and (contains-item '(sin cos) name) (is-call-to 'asin argument))
        (return (if (= name 'sin) (get-second argument) (build-cosine-of-arcsine (get-second argument)))))
    ; cos(pi/2 - asin(u)) is u, which is cos(acos(u))
    (if (and (= name 'cos) (is-call-to '+ argument) (= (count-items argument) 3) (= (get-third argument) '(* 1/2 π)))
        (do (define left (split-term (get-second argument)))
            (if (and (is-call-to 'asin (first left)) (= (get-second left) -1)) (return (get-second (first left))))))
    ; exp(2*ln(u)) is u^2
    (if (and (= name 'exp) (is-call-to '* argument) (= (count-items argument) 3)
             (is-number (get-second argument)) (is-call-to 'ln (get-third argument)))
        (return (build-power (get-second (get-third argument)) (get-second argument))))
    (if (= name 'sqrt) (build-power argument 1/2)
    (if (and (= name 'ln) (= argument 0)) (fail "ln(0) is undefined")
    (if (and (= name 'ln) (= argument 1)) 0
    ; ln(1/2) is -ln(2)
    (if (and (= name 'ln) (is-number argument) (= (get-numerator argument) 1) (not (is-approximate argument)))
        (list '* -1 (list 'ln (get-denominator argument)))
    (if (and (= name 'sin) (= argument 0)) 0
    (if (and (or (= name 'cos) (= name 'exp)) (= argument 0)) 1
    (if (and (= name 'exp) (is-call-to 'ln argument)) (get-second argument)
    (if (and (= name 'ln) (is-call-to 'exp argument) (is-number (get-second argument)))
        (get-second argument)
    (if (and (contains-item '(sin cos) name) (not (= (count-pis argument) nothing)))
        (build-sine-of-pis (+ (count-pis argument) (if (= name 'cos) 1/2 0)))
    (if (and (= name 'atan) (has-item (function (pair) (= (first pair) argument)) known-arctangents))
        (get-second (first (keep-items (function (pair) (= (first pair) argument)) known-arctangents)))
    (if (and (= name 'exp) (contains-imaginary argument) (not (= (split-complex argument) nothing)))
        (build-complex-number-from-parts (split-complex (list 'exp argument)))
    (if (and (= name 'abs) (contains-imaginary argument) (not (= (build-complex-size argument) nothing)))
        (build-complex-size argument)
    (if (= name 'abs) (build-absolute-value argument)
    (if (and (contains-item '(sin cos atan) name) (< (get-second (split-term argument)) 0))
        ; sin(-u) is -sin(u), and cos(-u) is cos(u)
        (build-product
          (list (if (= name 'cos) 1 -1) (list name (build-product (list -1 argument)))))
        (list name argument)))))))))))))))))

; sin(count*pi). Every cosine is a sine too: cos(u) is sin(u + pi/2).
(define build-sine-of-pis
  (function (count)
    (define turn (- count (* 2 (floor (/ count 2)))))
    (if (>= turn 1) (build-product (list -1 (build-sine-of-pis (- turn 1))))
    (if (> turn 1/2) (build-sine-of-pis (- 1 turn))
        (do
          (define known (keep-items (function (pair) (= (first pair) turn)) known-sines))
          (if (is-empty known)
              (list 'sin (build-product (list turn 'π)))
              (get-second (first known))))))))

(define known-sines
  (list (list 0 0)
        (list 1/6 1/2)
        (list 1/4 (build-root 1/2 1/2))
        (list 1/3 (build-root 3/4 1/2))
        (list 1/2 1)))

(define known-arctangents
  (list (list 0 0)
        (list (build-root 1/3 1/2) (list '* 1/6 'π))
        (list 1 (list '* 1/4 'π))
        (list (build-root 3 1/2) (list '* 1/3 'π))))

; abs(-2*pi*x) -> 2*pi*abs(x)
(define build-absolute-value
  (function (argument)
    (define pair (split-term argument))
    (define factors (if (is-call-to '* (first pair)) (rest (first pair)) (list (first pair))))
    (define others (keep-items (function (factor) (not (is-positive-constant factor))) factors))
    (define size (get-size (get-second pair)))
    (if (= size 0) 0
        (build-product
          (prepend size
            (join-lists (keep-items is-positive-constant factors)
                        (if (is-empty others) '()
                            (list (list 'abs (build-operation '* 1 others))))))))))

(define is-positive-constant
  (function (factor)
    (or (= factor 1) (is-pi factor)
        (and (is-call-to 'exp factor) (is-number (get-second factor))))))
