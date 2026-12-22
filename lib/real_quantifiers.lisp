; Real quantifier elimination in Lisp. Polynomial identities use coefficient matching.
; For degree <= 2, virtual substitution tests -infinity, every real root, and the
; interval immediately to its right. No numeric samples or approximate roots are used.
; A root is (u v d s), meaning (u + s*sqrt(d))/v, guarded by v != 0 and d >= 0.

(define qe-clean (function (p) (math:simplify (math:expand p))))
(define qe-cmp (function (op p) (rebuild-formula op (list (qe-clean p) 0))))
(define qe-and (function (parts) (fold-items build-and true parts)))
(define qe-or (function (parts) (fold-items build-or false parts)))

(define qe-coefficients
  (function (p x)
    (define cs (list-polynomial-coefficients (qe-clean p) x))
    (if (= cs nothing)
        (fail "real quantifiers need a polynomial in" (format-math x)))
    (map-items qe-clean cs)))

; Push negations to comparisons before distributing a quantifier.
(define qe-normal
  (function (condition negative)
    (if (= condition true) (return (not negative)))
    (if (= condition false) (return negative))
    (if (is-comparison condition) (return (if negative (build-not condition) condition)))
    (define op (first condition))
    (define parts (rest condition))
    (if (= op 'not) (return (qe-normal (first parts) (not negative))))
    (if (= op 'implies)
        (return (qe-normal (build-or (build-not (first parts)) (get-second parts)) negative)))
    (if (= op 'iff)
        (return (qe-normal
          (build-or (build-and (first parts) (get-second parts))
                    (build-and (build-not (first parts)) (build-not (get-second parts)))) negative)))
    (if (not (contains-item '(and or) op)) (fail "real quantifiers need polynomial comparisons"))
    ((if (= (= op 'and) negative) qe-or qe-and)
      (map-items (function (part) (qe-normal part negative)) parts))))

(define qe-real
  (function (all x condition)
    (set condition (qe-normal condition false))
    (if (not (contains-variable condition x)) (return condition))
    ; Universally true polynomial equality iff every coefficient vanishes, at any degree.
    (if (and all (is-call-to '== condition))
        (return (qe-and (map-items (function (c) (qe-cmp '== c))
          (qe-coefficients (subtract (get-second condition) (get-third condition)) x)))))
    (if (and all (is-call-to 'and condition))
        (return (qe-and (map-items (function (part) (qe-real true x part)) (rest condition)))))
    (if all (return (qe-normal (qe-exists x (qe-normal condition true)) true)))
    (qe-exists x condition)))

(define qe-exists
  (function (x condition)
    (if (not (contains-variable condition x)) (return condition))
    (if (is-call-to 'or condition)
        (return (qe-or (map-items (function (part) (qe-exists x part)) (rest condition)))))
    (define parts (if (is-call-to 'and condition) (rest condition) (list condition)))
    (define fixed (keep-items (function (part) (not (contains-variable part x))) parts))
    (define moving (keep-items (function (part) (contains-variable part x)) parts))
    (if (not (is-empty fixed))
        (return (build-and (qe-and fixed) (qe-exists x (qe-and moving)))))
    ; An equality gives an exact test point. Linear pivots avoid enumerating every
    ; inequality boundary in large systems. The vanishing coefficient is a separate branch.
    (define pivots (keep-items (function (part)
      (and (is-call-to '== part)
           (= (count-items (qe-coefficients (subtract (get-second part) (get-third part)) x)) 2))) moving))
    (if (not (is-empty pivots))
        (return (qe-linear-pivot x (first pivots) moving)))
    (qe-virtual x condition)))

(define qe-linear-pivot
  (function (x pivot parts)
    (define cs (qe-coefficients (subtract (get-second pivot) (get-third pivot)) x))
    (define c (first cs))
    (define b (get-second cs))
    (define others (qe-and (keep-items (function (part) (not (= part pivot))) parts)))
    (define regular (qe-cmp '!= b))
    (if (not (= regular false))
        (set regular (build-and regular (qe-at others x (list (subtract 0 c) b 0 0) false))))
    (define singular (build-and (qe-cmp '== b) (qe-cmp '== c)))
    (if (not (= singular false))
        (set singular (build-and singular (qe-exists x others))))
    (build-or regular singular)))

; Sign of u + v*sqrt(d), with d >= 0. Squaring is guarded by the signs of u,v.
(define qe-surd-positive
  (function (u v d)
    (define delta (subtract (raise u 2) (multiply (raise v 2) d)))
    (qe-or (list
      (qe-and (list (qe-cmp '> u) (qe-cmp '>= v)))
      (qe-and (list (qe-cmp '> u) (qe-cmp '< v) (qe-cmp '> delta)))
      (qe-and (list (qe-cmp '<= u) (qe-cmp '> v) (qe-cmp '< delta)))))))

(define qe-surd-zero
  (function (u v d)
    (build-and (qe-cmp '== (subtract (raise u 2) (multiply (raise v 2) d)))
               (qe-cmp '<= (multiply u v)))))

; Sign triple (negative zero positive).
(define qe-surd-sign
  (function (u v d)
    (set u (qe-clean u))
    (set v (qe-clean v))
    (if (or (= v 0) (= d 0)) (return (qe-sign u)))
    (list (qe-surd-positive (subtract 0 u) (subtract 0 v) d)
          (qe-surd-zero u v d) (qe-surd-positive u v d))))
(define qe-sign (function (p) (list (qe-cmp '< p) (qe-cmp '== p) (qe-cmp '> p))))
(define qe-lex-sign
  (function (left right)
    (list (build-or (first left) (build-and (get-second left) (first right)))
          (build-and (get-second left) (get-second right))
          (build-or (get-third left) (build-and (get-second left) (get-third right))))))
(define qe-test-sign
  (function (op signs)
    (if (= op '==) (get-second signs)
    (if (= op '!=) (build-not (get-second signs))
    (if (= op '<) (first signs)
    (if (= op '>) (get-third signs)
    (if (= op '<=) (build-or (first signs) (get-second signs))
        (build-or (get-third signs) (get-second signs)))))))))

(define qe-quadratic
  (function (p x)
    (define cs (qe-coefficients p x))
    (if (> (count-items cs) 3)
        (fail "parameterized real quantifiers support degree at most 2 in" (format-math x)))
    (while (< (count-items cs) 3) (set cs (join-lists cs (list 0))))
    cs))

; Evaluate a Boolean formula at a root, just to its right, or at -infinity (root=nothing).
(define qe-at
  (function (condition x root epsilon)
    (if (not (contains-variable condition x)) (return condition))
    (if (not (is-comparison condition))
        (return (build-logic (first condition)
          (map-items (function (part) (qe-at part x root epsilon)) (rest condition)))))
    ; An exact rational pivot can substitute into any polynomial degree. Equality
    ; needs no even denominator; order comparisons do, to preserve its sign.
    (if (and (not (= root nothing)) (= (get-last-item root) 0) (not epsilon))
        (do
          (define p (subtract (get-second condition) (get-third condition)))
          (define degree (- (count-items (qe-coefficients p x)) 1))
          (define value (substitute-polynomial-ratio p x (first root) (get-second root)))
          (if (and (not (contains-item '(== !=) (first condition))) (not (is-integer (/ degree 2))))
              (set value (multiply value (get-second root))))
          (return (qe-cmp (first condition) value))))
    (define cs (qe-quadratic (subtract (get-second condition) (get-third condition)) x))
    (define c (first cs))
    (define b (get-second cs))
    (define a (get-third cs))
    (if (= root nothing)
        (return (qe-test-sign (first condition)
          (qe-lex-sign (qe-sign a) (qe-lex-sign (qe-sign (subtract 0 b)) (qe-sign c))))))
    (define u (first root))
    (define v (get-second root))
    (define d (get-third root))
    (define s (get-last-item root))
    (define real (qe-clean (add (multiply a (add (raise u 2) (multiply (raise s 2) d)))
                                (add (multiply b (multiply u v)) (multiply c (raise v 2))))))
    (define radical (qe-clean (multiply s (add (multiply 2 (multiply a u)) (multiply b v)))))
    (define signs (qe-surd-sign real radical d))
    (if epsilon
        (do
          ; p'(root) with positive denominator v^2.
          (define derivative (qe-surd-sign
            (multiply v (add (multiply 2 (multiply a u)) (multiply b v)))
            (multiply 2 (multiply a (multiply s v))) d))
          (set signs (qe-lex-sign signs (qe-lex-sign derivative (qe-sign a))))))
    (qe-test-sign (first condition) signs)))

(define qe-virtual
  (function (x condition)
    (define atoms (keep-items (function (part) (contains-variable part x)) (list-atoms condition)))
    (define answer (qe-at condition x nothing false))
    (while (and (not (= answer true)) (not (is-empty atoms)))
      (define atom (first atoms))
      (if (not (is-comparison atom)) (fail "real quantifiers need polynomial comparisons"))
      (define cs (qe-quadratic (subtract (get-second atom) (get-third atom)) x))
      (define c (first cs))
      (define b (get-second cs))
      (define a (get-third cs))
      (define d (qe-clean (subtract (raise b 2) (multiply 4 (multiply a c)))))
      (define candidates
        (list (list (build-and (qe-cmp '== a) (qe-cmp '!= b)) (list (subtract 0 c) b 0 0))
              (list (build-and (qe-cmp '!= a) (qe-cmp '>= d)) (list (subtract 0 b) (multiply 2 a) d -1))
              (list (build-and (qe-cmp '!= a) (qe-cmp '>= d)) (list (subtract 0 b) (multiply 2 a) d 1))))
      (map-items (function (candidate)
        (if (not (= (first candidate) false))
            (set answer (build-or answer (build-and (first candidate)
              (build-or (qe-at condition x (get-second candidate) false)
                        (qe-at condition x (get-second candidate) true))))))) candidates)
      (set atoms (rest atoms)))
    answer))
