; Derivatives of functions of several unknowns: gradient, jacobian, hessian, divergence, curl and
; laplacian. The unknowns come as a list, like [x, y, z].

(define expect-unknowns
  (function (name value)
    (if (not (and (is-math-list value) (not (has-item (function (item) (not (is-unknown item))) (rest value)))
                  (> (count-items value) 1)))
        (fail (join-texts name " needs a list of unknowns, like [x, y]. Got " (format-math value))))
    (rest value)))

(define expect-field
  (function (name field unknowns)
    (if (not (and (is-vector field) (= (count-items (rest field)) (count-items unknowns))))
        (fail (join-texts name " needs one formula per unknown, like [x*y, y^2] with [x, y]. Got " (format-math field))))
    (rest field)))

(define derive-by-each
  (function (formula unknowns)
    (build-list (map-items (function (x) (math:derive (expect-formula formula) x)) unknowns))))

(document 'gradient "Vector calculus" "gradient(formula, unknowns)" "The derivatives of formula, one per unknown. It points where the formula grows the fastest."
  '(("formula" "a formula") ("unknowns" "a list, like [x, y]"))
  "unknown x, y; gradient(x^2*y, [x, y])")

(define math:gradient
  (function (formula unknowns) (derive-by-each formula (expect-unknowns "gradient" unknowns))))

(document 'jacobian "Vector calculus" "jacobian(formulas, unknowns)" "The matrix of derivatives: one row per formula, one column per unknown."
  '(("formulas" "a list of formulas") ("unknowns" "a list, like [x, y]"))
  "unknown r, a; jacobian([r*cos(a), r*sin(a)], [r, a])")

(define math:jacobian
  (function (formulas unknowns)
    (define names (expect-unknowns "jacobian" unknowns))
    (build-list (map-items (function (formula) (derive-by-each formula names)) (get-list-items formulas)))))

(document 'hessian "Vector calculus" "hessian(formula, unknowns)" "The matrix of second derivatives. Its eigenvalues tell a minimum from a maximum."
  '(("formula" "a formula") ("unknowns" "a list, like [x, y]"))
  "unknown x, y; hessian(x^3 + x*y^2, [x, y])")

(define math:hessian
  (function (formula unknowns) (math:jacobian (math:gradient formula unknowns) unknowns)))

(document 'divergence "Vector calculus" "divergence(field, unknowns)" "How much a vector field flows out of a point."
  '(("field" "a list of formulas, one per unknown") ("unknowns" "a list, like [x, y, z]"))
  "unknown x, y, z; divergence([x^2, x*y, z], [x, y, z])")

(define math:divergence
  (function (field unknowns)
    (define names (expect-unknowns "divergence" unknowns))
    (define total 0)
    (map-items
      (function (formula) (do (set total (add total (math:derive formula (first names)))) (set names (rest names))))
      (expect-field "divergence" field names))
    total))

(document 'curl "Vector calculus" "curl(field, unknowns)" "How much a vector field turns around a point. A list in 3 dimensions, one formula in 2."
  '(("field" "a list of 2 or 3 formulas") ("unknowns" "a list, like [x, y, z]"))
  "unknown x, y, z; curl([-y, x, 0], [x, y, z])")

(define math:curl
  (function (field unknowns)
    (define names (expect-unknowns "curl" unknowns))
    (define formulas (expect-field "curl" field names))
    (define size (count-items names))
    (if (not (or (= size 2) (= size 3))) (fail "curl works in 2 or 3 dimensions, got" size))
    (define turn
      (function (a b)
        (subtract (math:derive (get-item-at formulas b) (get-item-at names a))
                  (math:derive (get-item-at formulas a) (get-item-at names b)))))
    (if (= size 2) (turn 0 1) (build-list (list (turn 1 2) (turn 2 0) (turn 0 1))))))

(document 'laplacian "Vector calculus" "laplacian(formula, unknowns)" "The sum of the second derivatives. It is 0 for a steady temperature."
  '(("formula" "a formula") ("unknowns" "a list, like [x, y]"))
  "unknown x, y; laplacian(x^2 - y^2, [x, y])")

(define math:laplacian
  (function (formula unknowns) (math:divergence (math:gradient formula unknowns) unknowns)))
