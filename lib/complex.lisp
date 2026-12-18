; Complex numbers. The imaginary unit is the symbol ⅈ, so 3 + 4i is (+ 3 (* 4 ⅈ)).
; Unknowns stand for real numbers: re(x + 2i) is x.
;
; A formula splits into (real imaginary), each one a formula without ⅈ.

(load "simplify.lisp")

(document 'i "Constants" "i" "The imaginary unit: i^2 = -1. 2i is 2*i."
  '()
  "(1 + 2i)*(3 - i)")

; Programs can define i again, like e and pi.
(define math:i 'ⅈ)
(document 'ⅈ "Internal" "ⅈ" "The imaginary unit, as formulas hold it. Programs write i."
  '()
  "")
(define math:ⅈ 'ⅈ)

(define is-imaginary-unit (function (expression) (= expression 'ⅈ)))

(define contains-imaginary
  (function (formula)
    (if (is-list formula)
        (has-item contains-imaginary (rest formula))
        (is-imaginary-unit formula))))

; ---- Parts ----

(define add-parts
  (function (left right)
    (list (add (first left) (first right)) (add (get-second left) (get-second right)))))

; (a + b*i)*(c + d*i) = (a*c - b*d) + (a*d + b*c)*i
(define multiply-parts
  (function (left right)
    (define a (first left))
    (define b (get-second left))
    (define c (first right))
    (define d (get-second right))
    (list (subtract (multiply a c) (multiply b d))
          (add (multiply a d) (multiply b c)))))

; 1/(a + b*i) = (a - b*i)/(a^2 + b^2)
(define invert-parts
  (function (parts)
    (define a (first parts))
    (define b (get-second parts))
    (define size (add (multiply a a) (multiply b b)))
    (list (divide a size) (divide (multiply -1 b) size))))

(define maximum-complex-power 64)

(define raise-parts
  (function (parts exponent)
    (define result (list 1 0))
    (while (> exponent 0)
      (set result (multiply-parts result parts))
      (set exponent (- exponent 1)))
    result))

; Returns nothing for a formula it cannot split, like sin(i).
(define split-complex
  (function (formula)
    (if (not (contains-imaginary formula)) (list formula 0)
    (if (is-imaginary-unit formula) (list 0 1)
    (if (is-call-to '+ formula)
        (combine-parts add-parts (list 0 0) (rest formula))
    (if (is-call-to '* formula)
        (combine-parts multiply-parts (list 1 0) (rest formula))
    (if (and (is-call-to '^ formula) (is-integer (get-third formula))
             (<= (get-size (get-third formula)) maximum-complex-power))
        (do
          (define base (split-complex (get-second formula)))
          (if (= base nothing) nothing
              (if (< (get-third formula) 0)
                  (invert-parts (raise-parts base (- (get-third formula))))
                  (raise-parts base (get-third formula)))))
    (if (is-call-to 'exp formula)
        (do
          (define parts (split-complex (get-second formula)))
          (if (= parts nothing) nothing
              (do
                (define size (build-function-call 'exp (list (first parts))))
                (list (multiply size (build-function-call 'cos (list (get-second parts))))
                      (multiply size (build-function-call 'sin (list (get-second parts))))))))
        nothing))))))))

(define combine-parts
  (function (combine start formulas)
    (define total start)
    (while (and (not (= total nothing)) (not (is-empty formulas)))
      (define parts (split-complex (first formulas)))
      (set total (if (= parts nothing) nothing (combine total parts)))
      (set formulas (rest formulas)))
    total))

(define build-complex-number
  (function (real imaginary)
    (add real (multiply imaginary 'ⅈ))))

(define build-complex-number-from-parts
  (function (parts) (build-complex-number (first parts) (get-second parts))))

(define expect-complex-parts
  (function (name value)
    (define parts (split-complex (expect-formula value)))
    (if (= parts nothing)
        (fail (join-texts name " cannot split " (format-math value) " into real and imaginary parts")))
    parts))

; abs(3 + 4i) -> 5. Returns nothing if the formula does not split.
(define build-complex-size
  (function (argument)
    (define parts (split-complex argument))
    (if (= parts nothing) nothing
        (build-power
          (add (multiply (first parts) (first parts))
               (multiply (get-second parts) (get-second parts)))
          1/2))))

; ---- Functions of programs ----

(document 're "Complex" "re(z)" "The real part."
  '(("z" "a number or a formula"))
  "re(3 + 4i)")

(define math:re (function (value) (first (expect-complex-parts "re" value))))
(document 'im "Complex" "im(z)" "The imaginary part."
  '(("z" "a number or a formula"))
  "im(3 + 4i)")

(define math:im (function (value) (get-second (expect-complex-parts "im" value))))

(document 'conj "Complex" "conj(z)" "The conjugate: a + b*i becomes a - b*i."
  '(("z" "a number or a formula"))
  "conj(3 + 4i)")

(define math:conj
  (function (value)
    (define parts (expect-complex-parts "conj" value))
    (build-complex-number (first parts) (multiply -1 (get-second parts)))))

(document 'arg "Complex" "arg(z)" "The angle of z, in radians."
  '(("z" "a number or a formula"))
  "arg(1 + i)")

; The angle of a + b*i from -pi (excluded) to pi, for numbers a and b.
(define math:arg
  (function (value)
    (define parts (expect-complex-parts "arg" value))
    (define a (first parts))
    (define b (get-second parts))
    (if (not (are-numbers a b)) (fail "arg expects a + b*i with numbers a and b, got" (format-math value)))
    (if (and (= a 0) (= b 0)) (fail "arg of 0 is undefined")
    (if (= a 0) (list '* (if (> b 0) 1/2 -1/2) 'π)
    (if (> a 0) (build-function-call 'atan (list (/ b a)))
    (if (= b 0) 'π
        (add (build-function-call 'atan (list (/ b a)))
             (list '* (if (> b 0) 1 -1) 'π))))))))

; ---- Simplifying ----

(document 'rationalize_imaginary "Complex" "rationalize_imaginary(formula)" "Takes i out of the bottom of fractions: 1/(1 + i) becomes (1 - i)/2."
  '(("formula" "a formula with i"))
  "rationalize_imaginary(1/(1 + i))")
; 1/(1 + i) -> (1 - i)/2, by multiplying the top and bottom with the conjugate.
(define math:rationalize_imaginary
  (function (formula)
    (if (not (contains-imaginary formula)) formula
    (if (and (is-call-to '^ formula) (is-integer (get-third formula)) (< (get-third formula) 0)
             (contains-imaginary (get-second formula)))
        (rationalize-power (get-second formula) (- (get-third formula)) formula)
    (if (is-list formula)
        (rebuild-formula (first formula) (map-items math:rationalize_imaginary (rest formula)))
        formula)))))

(define rationalize-power
  (function (base exponent formula)
    (define parts (split-complex base))
    (if (= parts nothing) formula
        (do
          (define conjugate
            (build-complex-number (first parts) (multiply -1 (get-second parts))))
          (define size (add (multiply (first parts) (first parts))
                            (multiply (get-second parts) (get-second parts))))
          (if (or (contains-imaginary size) (> exponent maximum-complex-power)) formula
              (multiply (math:expand (raise conjugate exponent)) (raise size (- exponent))))))))
