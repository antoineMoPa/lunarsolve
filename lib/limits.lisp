; limit(formula, x, a): what formula tends to when x tends to a.
;
; The formula is rewritten with a small positive t: x is a + t, a - t, 1/t or -1/t. Then it is
; expanded around t = 0. An expansion is a list of groups ((growth order terms)...):
;
;   growth  the terms of h in a factor exp(h) that no power of t can express, like exp(-1/t)
;   order   terms from this power of t on are unknown. exact-order when there are none
;   terms   ((power coefficient)...), the lowest power first
;
; Coefficients can hold the unknown log-of-t, which stands for ln(t). One group outgrows another
; when the difference of their growths tends to infinity.
;
; Lisp cannot catch a failure, so an expansion that does not work is nothing, and limit-problem
; says why. The problem 'precision means: try again with more terms.

(load "functions.lisp")

(define exact-order 1000000)
(define tiny-t (math:make_hidden_unknown "t"))
(define log-of-t (math:make_hidden_unknown "log"))
(define limit-problem nothing)
(define expansion-length 5)
(define maximum-group-powers 3)

(define report-limit-problem
  (function (problem)
    (if (= limit-problem nothing) (set limit-problem problem))
    nothing))

(define pick-lower (function (a b) (if (< a b) a b)))

; ---- Lists of terms ----

(define tidy-coefficient
  (function (coefficient) (if (is-list coefficient) (math:simplify coefficient) coefficient)))

; Sorts by power, adds equal powers, and leaves out zeros and what the order hides.
(define tidy-terms
  (function (terms order)
    (define merged (merge-pairs add (keep-items (function (term) (< (first term) order)) terms)))
    (sort-items (function (a b) (< (first a) (first b)))
      (keep-items (function (term) (not (= (get-second term) 0)))
        (map-items (function (term) (list (first term) (tidy-coefficient (get-second term)))) merged)))))

(define add-term-lists (function (a b) (tidy-terms (join-lists a b) exact-order)))

(define scale-terms
  (function (terms factor)
    (tidy-terms
      (map-items (function (term) (list (first term) (multiply factor (get-second term)))) terms) exact-order)))

; ---- Groups ----

(define build-group (function (growth order terms) (list growth order (tidy-terms terms order))))

(define build-constant-expansion
  (function (value) (if (= value 0) '() (list (list '() exact-order (list (list 0 value)))))))

; Groups with the same growth merge.
(define add-expansions
  (function (left right)
    (fold-items
      (function (groups group)
        (define same (keep-items (function (other) (= (first other) (first group))) groups))
        (if (is-empty same) (prepend group groups)
            (do
              (define other (first same))
              (define order (pick-lower (get-second other) (get-second group)))
              (define merged
                (build-group (first group) order (join-lists (get-third other) (get-third group))))
              (define others
                (keep-items (function (kept) (not (= (first kept) (first group)))) groups))
              ; An exact 0 disappears. An unknown rest stays.
              (if (and (is-empty (get-third merged)) (= order exact-order)) others
                  (prepend merged others)))))
      left right)))

(define get-lowest-power
  (function (group) (if (is-empty (get-third group)) (get-second group) (first (first (get-third group))))))

(define multiply-groups
  (function (left right)
    (define low-left (get-lowest-power left))
    (define low-right (get-lowest-power right))
    (define order
      (pick-lower
        (pick-lower
          (if (= (get-second left) exact-order) exact-order (+ (get-second left) low-right))
          (if (= (get-second right) exact-order) exact-order (+ (get-second right) low-left)))
        ; Two exact factors have an exact product, so nothing is cut while it stays short.
        (if (and (= (get-second left) exact-order) (= (get-second right) exact-order)) exact-order
            (+ low-left low-right expansion-length))))
    (build-group (add-term-lists (first left) (first right)) order
      (fold-items
        (function (products term)
          (join-lists products
            (map-items
              (function (other)
                (list (+ (first term) (first other)) (multiply (get-second term) (get-second other))))
              (get-third right))))
        '() (get-third left)))))

(define multiply-expansions
  (function (left right)
    (fold-items
      (function (total group)
        (fold-items (function (sum other) (add-expansions sum (list (multiply-groups group other)))) total right))
      '() left)))

(define scale-expansion
  (function (expansion factor) (multiply-expansions expansion (build-constant-expansion factor))))

; ---- Signs ----

; -1, 0 or 1 for a coefficient, when t is tiny. nothing when an unknown decides.
(define find-coefficient-sign
  (function (coefficient)
    (if (contains-variable coefficient log-of-t)
        (do
          (define limit (find-limit-in-log coefficient))
          (if (= limit nothing) nothing
          (if (is-infinity limit) 1
          (if (is-minus-infinity limit) -1
          ; A coefficient that tends to 0 keeps the sign of its inverse.
          (if (= limit 0)
              (do (define inverse (find-limit-in-log (raise coefficient -1)))
                  (if (is-infinity inverse) 1 (if (is-minus-infinity inverse) -1 nothing)))
              (find-coefficient-sign limit))))))
        (do
          (define number (approximate-formula coefficient 15))
          (if (is-number number) (if (> number 0) 1 (if (< number 0) -1 0))
              (report-limit-problem
                (join-texts "the limit depends on the sign of " (format-math coefficient))))))))

; ln(t) tends to -infinity, which is -1/s for a tiny s.
(define find-limit-in-log
  (function (coefficient)
    (find-one-sided-limit (math:replace coefficient log-of-t (list '* -1 (list '^ tiny-t -1))))))

; The sign of exp(h): -1 when it decays, 1 when it grows, 0 without h.
(define find-growth-sign
  (function (growth) (if (is-empty growth) 0 (find-coefficient-sign (get-second (first growth))))))

(define is-outgrowing
  (function (left right)
    (= (find-growth-sign (add-term-lists (first left) (scale-terms (first right) -1))) 1)))

(define find-dominant-group
  (function (groups)
    (fold-items (function (best group) (if (is-outgrowing group best) group best)) (first groups) (rest groups))))

(define remove-group
  (function (groups removed) (keep-items (function (group) (not (= (first group) (first removed)))) groups)))

; ---- Powers ----

; sum of coefficients[n] * small^n. small has positive powers of t, or decaying groups.
(define sum-powers
  (function (get-coefficient small)
    (define total (build-constant-expansion (get-coefficient 0)))
    (if (is-empty small) (return total))
    (define power (build-constant-expansion 1))
    (define lowest
      (fold-items pick-lower exact-order
        (map-items get-lowest-power (keep-items (function (group) (is-empty (first group))) small))))
    (define count 1)
    (define last
      (if (= lowest exact-order) maximum-group-powers (- (floor (- (/ expansion-length lowest))))))
    (while (<= count last)
      (set power (cut-expansion (multiply-expansions power small)))
      (set total (add-expansions total (scale-expansion power (get-coefficient count))))
      (set count (+ count 1)))
    ; What the sum leaves out.
    (if (= lowest exact-order) total
        (add-expansions total (list (list '() (* lowest (+ last 1)) '()))))))

; Keeps the powers below expansion-length.
(define cut-expansion
  (function (groups)
    (map-items
      (function (group)
        (if (has-item (function (term) (>= (first term) expansion-length)) (get-third group))
            (build-group (first group) (pick-lower (get-second group) expansion-length) (get-third group))
            group))
      groups)))

(define compute-binomial-coefficient
  (function (exponent count)
    (define result 1)
    (while (> count 0)
      (set result (multiply result (divide (subtract exponent (- count 1)) count)))
      (set count (- count 1)))
    result))

; Splits an expansion into (group lead rest): lead is its largest term, and
; expansion = exp(growth) * lead * (1 + rest).
(define split-leading-term
  (function (groups)
    (if (is-empty groups) (return nothing))
    (define dominant (find-dominant-group groups))
    (if (is-empty (get-third dominant)) (return (report-limit-problem 'precision)))
    (define lead (first (get-third dominant)))
    (define inverse
      (list (list (scale-terms (first dominant) -1) exact-order
                  (list (list (- (first lead)) (raise (get-second lead) -1))))))
    (define others
      (join-lists
        (if (and (= (count-items (get-third dominant)) 1) (= (get-second dominant) exact-order)) '()
            (list (list (first dominant) (get-second dominant) (rest (get-third dominant)))))
        (remove-group groups dominant)))
    (list (first dominant) lead (multiply-expansions others inverse))))

(define raise-expansion
  (function (groups exponent)
    (if (= exponent 1) (return groups))
    (if (is-empty groups)
        (return (if (> exponent 0) '() (report-limit-problem "the formula divides by 0"))))
    (if (and (is-integer exponent) (> exponent 0) (<= exponent 8))
        (do
          (define product groups)
          (while (> exponent 1)
            (set product (multiply-expansions product groups))
            (set exponent (- exponent 1)))
          (return product)))
    (define parts (split-leading-term groups))
    (if (= parts nothing) (return nothing))
    (define lead (get-second parts))
    (multiply-expansions
      (list (list (scale-terms (first parts) exponent) exact-order
                  (list (list (* (first lead) exponent) (raise (get-second lead) exponent)))))
      (sum-powers (function (count) (compute-binomial-coefficient exponent count)) (get-third parts)))))

; ---- exp and ln ----

(define expand-logarithm
  (function (groups)
    (define parts (split-leading-term groups))
    (if (= parts nothing)
        (return (if (= limit-problem nothing) (report-limit-problem "the formula takes ln(0)") nothing)))
    (define lead (get-second parts))
    (define start
      (join-lists (first parts)
        (list (list 0 (add (call-known-function 'ln (get-second lead)) (multiply (first lead) log-of-t))))))
    (add-expansions
      (list (build-group '() exact-order start))
      (sum-powers
        (function (count) (if (= count 0) 0 (/ (if (is-integer (/ count 2)) -1 1) count)))
        (get-third parts)))))

(define compute-factorial
  (function (n) (if (< n 2) 1 (* n (compute-factorial (- n 1))))))

(define expand-exponential
  (function (groups)
    (define plain (keep-items (function (group) (is-empty (first group))) groups))
    (define others (keep-items (function (group) (not (is-empty (first group)))) groups))
    (if (has-item (function (group) (not (= (find-growth-sign (first group)) -1))) others)
        (return (report-limit-problem "the formula grows faster than any exponential")))
    (define group (if (is-empty plain) (list '() exact-order '()) (first plain)))
    (if (<= (get-second group) 0) (return (report-limit-problem 'precision)))
    (define growth (keep-items (function (term) (< (first term) 0)) (get-third group)))
    (define small (keep-items (function (term) (> (first term) 0)) (get-third group)))
    (define middle
      (fold-items (function (sum term) (add sum (get-second term))) 0
        (keep-items (function (term) (= (first term) 0)) (get-third group))))
    (define slope (tidy-coefficient (math:derive middle log-of-t)))
    (define power 0)
    ; exp(a*ln(t) + b) is t^a * exp(b)
    (if (is-number slope)
        (do (set power slope) (set middle (tidy-coefficient (subtract middle (multiply slope log-of-t)))))
    (if (contains-variable slope log-of-t)
        (do (set growth (join-lists growth (list (list 0 middle)))) (set middle 0))
        (return (report-limit-problem (join-texts "the limit depends on " (format-math slope))))))
    (multiply-expansions
      (list (list growth exact-order (list (list power (call-known-function 'exp middle)))))
      (sum-powers (function (count) (/ 1 (compute-factorial count)))
        (add-expansions (if (and (is-empty small) (= (get-second group) exact-order)) '()
                            (list (list '() (get-second group) small)))
                        others)))))

; ---- Other functions ----

; The limit of an expansion: a formula, infinity, -infinity, or nothing.
(define find-expansion-limit
  (function (groups)
    (if (is-empty groups) (return 0))
    (define dominant (find-dominant-group groups))
    (define growth-sign (find-growth-sign (first dominant)))
    (if (= growth-sign nothing) (return nothing))
    (if (= growth-sign -1) (return 0))
    (define terms (get-third dominant))
    (if (is-empty terms)
        (return (if (and (= growth-sign 0) (> (get-second dominant) 0)) 0 (report-limit-problem 'precision))))
    (define lead (first terms))
    (if (and (= growth-sign 0) (> (first lead) 0)) (return 0))
    (if (and (= growth-sign 0) (= (first lead) 0))
        (return (if (contains-variable (get-second lead) log-of-t) (find-limit-in-log (get-second lead))
                    (get-second lead))))
    (define sign (find-coefficient-sign (get-second lead)))
    (if (= sign nothing) nothing
    (if (= sign 0) (report-limit-problem 'precision)
        (if (= sign 1) '∞ '(* -1 ∞))))))

; The functions that equal their Taylor series around any point they are defined at.
(define expandable-names '(sin cos atan asin erf))

(define expand-taylor
  (function (name groups value)
    (define u (math:make_hidden_unknown "u"))
    (define derivatives (list (list name u)))
    (define get-derivative
      (function (count)
        (while (<= (count-items derivatives) count)
          (set derivatives (join-lists derivatives
            (list (math:simplify (math:derive (get-item-at derivatives (- (count-items derivatives) 1)) u))))))
        (divide (math:simplify (math:replace (get-item-at derivatives count) u value)) (compute-factorial count))))
    (sum-powers get-derivative (add-expansions groups (build-constant-expansion (multiply -1 value))))))

(define expand-call
  (function (name groups)
    (if (= name 'exp) (return (expand-exponential groups)))
    (if (= name 'ln) (return (expand-logarithm groups)))
    (if (contains-item '(abs relu step) name)
        (do
          (define parts (split-leading-term groups))
          (if (and (= parts nothing) (is-empty groups))
              (return (if (= name 'step) (build-constant-expansion 1) '())))
          (if (= parts nothing) (return nothing))
          (define sign (find-coefficient-sign (get-second (get-second parts))))
          (if (= sign nothing) (return nothing))
          (return (if (= name 'abs) (scale-expansion groups sign)
                  (if (= sign -1) '()
                  (if (= name 'relu) groups (build-constant-expansion 1)))))))
    ; tanh and sigmoid are fractions of exponentials.
    (if (or (= name 'tanh) (= name 'sigmoid))
        (do
          (define scale (if (= name 'tanh) -2 -1))
          (define decay (expand-exponential (scale-expansion groups scale)))
          (if (= decay nothing) (return nothing))
          (define bottom (raise-expansion (add-expansions (build-constant-expansion 1) decay) -1))
          (return (if (or (= bottom nothing) (= name 'sigmoid)) bottom
                      (add-expansions (scale-expansion bottom 2) (build-constant-expansion -1))))))
    (define value (find-expansion-limit groups))
    (if (= value nothing) (return nothing))
    (if (is-infinite value)
        (do
          (define sign (if (is-infinity value) 1 -1))
          (if (= name 'erf) (return (build-constant-expansion sign)))
          (if (= name 'atan)
              (do
                (define inverse (raise-expansion groups -1))
                (if (= inverse nothing) (return nothing))
                (return (add-expansions (build-constant-expansion (list '* (/ sign 2) 'π))
                                        (scale-expansion (expand-call 'atan inverse) -1)))))
          (return (report-limit-problem
            (if (contains-item '(sin cos) name)
                (join-texts (format-value name) " keeps oscillating")
                (join-texts "limit does not know " (format-value name) " near infinity"))))))
    (if (and (contains-item expandable-names name)
             (not (and (= name 'asin) (is-number value) (= (get-size value) 1))))
        (return (expand-taylor name groups value)))
    (report-limit-problem (join-texts "limit does not know " (format-value name) " yet"))))

; ---- Formulas ----

(define expand-around-zero
  (function (formula)
    (if (= formula tiny-t) (return (list (list '() exact-order '((1 1))))))
    (if (not (contains-variable formula tiny-t)) (return (build-constant-expansion formula)))
    (define operation (first formula))
    (if (or (= operation '+) (= operation '*))
        (do
          (define total (build-constant-expansion (if (= operation '+) 0 1)))
          (define operands (rest formula))
          (while (not (is-empty operands))
            (define part (expand-around-zero (first operands)))
            (if (= part nothing) (return nothing))
            (set total (if (= operation '+) (add-expansions total part) (multiply-expansions total part)))
            (set operands (rest operands)))
          (return total)))
    (if (= operation '^)
        (do
          (define exponent (get-third formula))
          (define base (expand-around-zero (get-second formula)))
          (if (= base nothing) (return nothing))
          (if (is-number exponent) (return (raise-expansion base exponent)))
          ; u^v is exp(v*ln(u))
          (define power (expand-around-zero exponent))
          (if (= power nothing) (return nothing))
          (define logarithm (expand-logarithm base))
          (if (= logarithm nothing) (return nothing))
          (return (expand-exponential (multiply-expansions power logarithm)))))
    (if (not (= (count-items formula) 2))
        (return (report-limit-problem (join-texts "limit does not know " (format-value operation) " yet"))))
    (define argument (expand-around-zero (get-second formula)))
    (if (= argument nothing) nothing (expand-call operation argument))))

; The limit of a formula of tiny-t when it tends to 0 from above. Tries with more terms when the
; first ones cancel. nothing, with limit-problem, when there is no answer.
(define find-one-sided-limit
  (function (formula)
    (define outer-length expansion-length)
    (define lengths '(3 6 12))
    (define result nothing)
    (while (not (is-empty lengths))
      (set expansion-length (first lengths))
      (set limit-problem nothing)
      (define expansion (expand-around-zero formula))
      (set result (if (= expansion nothing) nothing (find-expansion-limit expansion)))
      (set lengths (if (and (= result nothing) (= limit-problem 'precision)) (rest lengths) '())))
    (set expansion-length outer-length)
    (if (= result nothing) nothing (math:simplify result))))

; side is 1 from above, -1 from below.
(define find-limit
  (function (formula x target side)
    (define inverse (list '^ tiny-t -1))
    (define position
      (if (is-infinity target) inverse
      (if (is-minus-infinity target) (list '* -1 inverse)
          (add target (multiply side tiny-t)))))
    (find-one-sided-limit (math:replace formula x position))))

(define explain-limit-problem
  (function ()
    (if (= limit-problem 'precision) "its terms keep cancelling"
    (if (= limit-problem nothing) "" limit-problem))))

(document 'limit "Calculus" "limit(formula, x, a, side)" "What formula tends to when x tends to a. a can be infinity or -infinity."
  '(("formula" "a formula of x")
   ("x" "the unknown that moves")
   ("a" "where x goes: a number, a formula, infinity or -infinity")
   ("side" "optional: \"left\" for x below a only, \"right\" for x above a"))
  "unknown x; limit(sin(x)/x, x, 0)")

(define math:limit
  (function (arguments)
    (define size (count-items arguments))
    (if (not (or (= size 3) (= size 4))) (fail "write limit(formula, x, a), like limit(sin(x)/x, x, 0)"))
    (define formula (expect-formula (first arguments)))
    (define x (get-second arguments))
    (define target (expect-formula (get-third arguments)))
    (define side (if (= size 4) (get-item-at arguments 3) nothing))
    (if (not (is-unknown x)) (fail "limit needs an unknown as its second argument, like limit(1/x, x, infinity)"))
    (if (not (or (= side nothing) (= side "left") (= side "right")))
        (fail "the side of a limit is \"left\" or \"right\", got" (format-math side)))
    (define explain
      (function (value)
        (if (= value nothing)
            (fail (join-texts "cannot find the limit of " (format-math formula) ": " (explain-limit-problem))))
        value))
    (if (or (= side "left") (= side "right") (is-infinite target))
        (return (explain (find-limit formula x target (if (= side "left") -1 1)))))
    (define right (explain (find-limit formula x target 1)))
    (define left (explain (find-limit formula x target -1)))
    (if (or (= left right) (= (math:simplify (subtract left right)) 0)) right
        (fail (join-texts "there is no limit: " (format-math left) " from the left, "
                          (format-math right) " from the right")))))
