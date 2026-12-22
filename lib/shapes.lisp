; What every geometry file shares: how shapes are written, checks, and the conditions under
; which a construction exists. Coordinates are numbers or formulas, always exact.
;
;   ([] x y)            a point, the plain list [x, y]
;   (line a b c)        a*x + b*y + c == 0
;   (segment P Q)       from point P to point Q
;   (ray P Q)           from point P, through point Q
;   (circle C s)        center C, and s the SQUARE of the radius, which stays free of roots
;   (polygon P Q R...)  the corners in order, without the first one again at the end
;
; geometry.lisp builds them, geometry_pictures.lisp draws them.

(load "library.lisp")
(load "matrices.lisp")

(define shape-kinds '(line segment ray circle polygon))

(define is-shape
  (function (value)
    (and (is-list value) (not (is-empty value)) (contains-item shape-kinds (first value)))))

(define is-point
  (function (value)
    (and (is-vector value) (= (count-vector-items value) 2)
         (not (has-item (function (item) (not (is-formula item))) (rest value))))))

; A line, a segment or a ray.
(define is-straight
  (function (value) (and (is-shape value) (contains-item '(line segment ray) (first value)))))

(define get-x get-second)
(define get-y get-third)
(define build-point (function (x y) (list '[] x y)))

; [x, y, z]: draw shows points and segments of space in 3D.
(define is-space-point
  (function (value)
    (and (is-vector value) (= (count-vector-items value) 3)
         (not (has-item (function (item) (not (is-formula item))) (rest value))))))

(define is-any-point (function (value) (or (is-point value) (is-space-point value))))

(define expect-any-point
  (function (name value)
    (if (not (is-any-point value))
        (fail name "expects a point like [1, 2] or [1, 2, 3], got" (format-math value)))
    value))

; Works on the coordinates of two points, in the plane or in space.
(define combine-points
  (function (combine p q)
    (if (not (= (count-items p) (count-items q)))
        (fail "a point of the plane and a point of space do not mix, got"
              (format-math p) "and" (format-math q)))
    (combine-items combine (rest p) (rest q))))

(define expect-point
  (function (name value)
    (if (not (is-point value)) (fail name "expects a point like [1, 2], got" (format-math value)))
    value))

(define expect-straight
  (function (name value)
    (if (not (is-straight value))
        (fail name "expects a line, a segment or a ray, got" (format-math value)))
    value))

(define expect-circle
  (function (name value)
    (if (not (is-call-to 'circle value)) (fail name "expects a circle, got" (format-math value)))
    value))

; f(a, b, c) and f([a, b, c]) both give (a b c). A lone point is one point.
(define list-point-arguments
  (function (name arguments)
    (define points
      (if (and (= (count-items arguments) 1) (is-math-list (first arguments))
               (not (is-point (first arguments))))
          (rest (first arguments))
          arguments))
    (map-items (function (point) (expect-point name point)) points)
    points))

; One standard form, so that equal formulas become equal lists.
; Longer ones go to geometry_proofs.lisp, because simplify slows down quickly with length.
(define longest-simplified-formula 200)

(define tidy-formula
  (function (formula)
    (if (is-number formula) formula
    (if (> (math:count_parts formula) longest-simplified-formula) (tidy-long-formula formula)
        (math:simplify (math:expand formula))))))

(define tidy-point
  (function (point) (build-list (map-items math:simplify (rest point)))))

; Twice the signed area of the triangle p q r. Above 0 when p, q, r turn counterclockwise,
; 0 when they are on one line.
(define measure-turn
  (function (p q r)
    (tidy-formula
      (subtract
        (multiply (subtract (get-x q) (get-x p)) (subtract (get-y r) (get-y p)))
        (multiply (subtract (get-y q) (get-y p)) (subtract (get-x r) (get-x p)))))))

(define measure-squared-distance
  (function (p q)
    (define gaps (combine-points subtract p q))
    (tidy-formula (sum-items (map-items (function (gap) (raise gap 2)) gaps)))))

; ---- Conditions ----
; circumcenter(p, q, r) divides by measure-turn(p, q, r), so with unknown coordinates it only
; exists when that is not 0. Arguments are calculated before prove(...) sees them, and
; simplify can cancel a denominator. So each construction notes its conditions next to its
; result, and what is built from that result takes them over.
;
; A condition is (formula text): true where formula is not 0. The text completes "true, when ".

; Newest first: (value (condition...))
(define shape-conditions '())

(define find-conditions
  (function (value)
    (define found (keep-items (function (entry) (= (first entry) value)) shape-conditions))
    (define own (if (is-empty found) '() (get-second (first found))))
    ; The points of a shape bring theirs.
    (if (or (is-shape value) (and (is-math-list value) (not (is-point value))))
        (fold-items merge-conditions own (map-items find-conditions (rest value)))
        own)))

(define merge-conditions
  (function (left right)
    (join-lists left
      (keep-items
        (function (condition)
          (not (has-item (function (known) (= (first known) (first condition))) left)))
        right))))

; Returns result. inputs are the values it was built from, conditions its own (formula text).
; A condition on plain numbers is already settled, so it is left out.
(define note-conditions
  (function (result inputs conditions)
    (define own
      (keep-items (function (condition) (not (is-empty (list-variables (first condition))))) conditions))
    (define all (fold-items merge-conditions own (map-items find-conditions inputs)))
    (if (not (is-empty all))
        (set shape-conditions
          (prepend (list result all)
            (keep-items (function (entry) (not (= (first entry) result))) shape-conditions))))
    result))
