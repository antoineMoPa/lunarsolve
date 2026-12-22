; Lengths, areas and angles of shapes, their equations, and tests like collinear(p, q, r).

(load "shapes.lisp")

; ---- Lengths and areas ----

(document 'distance "Geometry" "distance(left, right)" "How far apart two points are, or a point and a line, a segment, a ray or a circle."
  '(("left, right" "two points, or a point and a shape"))
  "distance([0, 0], line([0, 2], [2, 0]))")

(define math:distance
  (function (left right)
    (define p (if (is-any-point left) left (expect-any-point "distance" right)))
    (define other (if (is-any-point left) right left))
    (if (and (is-space-point p) (is-shape other))
        (fail "distance to a shape works in the plane. In space, it takes two points"))
    (note-conditions
      (if (is-any-point other) (build-square-root (measure-squared-distance p other))
      (if (is-straight other) (measure-distance-to-straight p other)
      (if (is-call-to 'circle other)
          (math:abs (subtract (build-square-root (measure-squared-distance p (get-second other)))
                              (build-square-root (get-third other))))
          (fail "distance expects points, lines or circles, got" (format-math other)))))
      (list left right) '())))

(define measure-distance-to-straight
  (function (p straight)
    (define line (convert-to-line straight))
    (if (is-within-straight (find-foot line p) straight)
        (tidy-formula (divide (math:abs (tidy-formula (measure-line-at line p)))
                              (build-square-root (measure-line-size line))))
        (do
          ; The closest point is an end.
          (define to-start (measure-squared-distance p (get-second straight)))
          (define to-end (measure-squared-distance p (get-third straight)))
          (build-square-root
            (if (is-call-to 'ray straight) to-start
            (if (= (find-sign (subtract to-start to-end)) 1) to-end to-start)))))))

(document 'area "Geometry" "area(shape)" "The area of a polygon or a circle."
  '(("shape" "a polygon whose sides do not cross, or a circle"))
  "area(polygon([0, 0], [4, 0], [1, 3]))")

(define math:area
  (function (shape)
    (note-conditions
      (if (is-call-to 'circle shape) (multiply 'π (get-third shape))
      (if (is-call-to 'polygon shape)
          (math:abs (tidy-formula (multiply 1/2 (measure-signed-double-area shape))))
          (fail "area expects a polygon or a circle, got" (format-math shape))))
      (list shape) '())))

(document 'perimeter "Geometry" "perimeter(shape)" "The length around a polygon or a circle."
  '(("shape" "a polygon or a circle"))
  "perimeter(polygon([0, 0], [4, 0], [0, 3]))")

(define math:perimeter
  (function (shape)
    (note-conditions
      (if (is-call-to 'circle shape) (multiply 2 (multiply 'π (build-square-root (get-third shape))))
      (if (is-call-to 'polygon shape)
          (sum-items
            (map-items
              (function (edge) (build-square-root (measure-squared-distance (get-second edge) (get-third edge))))
              (list-polygon-edges shape)))
          (fail "perimeter expects a polygon or a circle, got" (format-math shape))))
      (list shape) '())))

(document 'angle "Geometry" "angle(p, vertex, q)" "The angle at vertex between its sides to p and q, in radians from 0 to pi."
  '(("p" "a point on one side")
   ("vertex" "the corner")
   ("q" "a point on the other side"))
  "angle([1, 0], [0, 0], [1, 1])")

(define math:angle
  (function (p vertex q)
    (map-items (function (point) (expect-any-point "angle" point)) (list p vertex q))
    (if (or (= (measure-squared-distance p vertex) 0) (= (measure-squared-distance q vertex) 0))
        (fail "angle needs its vertex apart from the other two points, got" (format-math vertex) "twice"))
    (define across
      (if (is-space-point vertex) (measure-space-turn vertex p q) (math:abs (measure-turn vertex p q))))
    (define along (tidy-formula (measure-dot vertex p q)))
    (define sign (find-sign along))
    (if (= sign nothing) (fail "angle needs numbers: unknowns do not tell a sharp angle from a wide one"))
    (if (= sign 0) (multiply 1/2 'π)
        (do
          (define sharp (math:atan (math:simplify (divide across along))))
          (if (= sign 1) sharp (add 'π sharp))))))

; Twice the area of the triangle p q r in space: the length of a cross product.
(define measure-space-turn
  (function (p q r)
    (define normal (math:cross (subtract-points q p) (subtract-points r p)))
    (build-square-root (multiply normal normal))))

; ---- Equations ----

(document 'equation "Geometry" "equation(shape)" "The equation of a line or a circle, in x and y."
  '(("shape" "a line or a circle. For a segment or a ray, the line it lies on"))
  "equation(circle([0, 0], [4, 0], [1, 3]))")

(define math:equation
  (function (shape)
    (if (has-item (function (name) (contains-variable shape name)) '(x y))
        (fail "equation writes its answer with x and y, so the shape cannot hold them"))
    (if (is-straight shape) (build-line-equation (convert-to-line shape))
    (if (is-call-to 'circle shape)
        (list '==
          (add (raise (subtract 'x (get-x (get-second shape))) 2)
               (raise (subtract 'y (get-y (get-second shape))) 2))
          (get-third shape))
        (fail "equation expects a line or a circle, got" (format-math shape))))))

; y == 2*x + 1 and x == 3 when the numbers are known, or else a*x + b*y + c == 0.
(define build-line-equation
  (function (line)
    (define a (get-line-a line))
    (define b (get-line-b line))
    (define c (get-line-c line))
    (define solve-for
      (function (name divisor others)
        (list '== name (tidy-formula (divide others (multiply -1 divisor))))))
    (define is-known (function (factor) (and (is-empty (list-variables factor)) (not (= factor 0)))))
    (if (is-known b) (solve-for 'y b (add (multiply a 'x) c))
    (if (and (= b 0) (is-known a)) (solve-for 'x a c)
        (list '== (tidy-formula (add (add (multiply a 'x) (multiply b 'y)) c)) 0)))))

; ---- Tests ----
; True or false, or an equation like collinear([0, 0], [1, 1], [u, 2]) -> -u + 2 == 0 when
; unknowns decide. prove(...) settles the equations that always hold.

; The test holds where every formula is 0.
(define decide-test
  (function (formulas inputs)
    (define has-conditions (not (is-empty (fold-items merge-conditions '() (map-items find-conditions inputs)))))
    (define left
      (map-items (function (formula) (decide-formula formula has-conditions)) formulas))
    (if (contains-item left false) false
        (do
          (define open (keep-items (function (result) (not (= result true))) left))
          (if (is-empty open) true
              (note-conditions (if (= (count-items open) 1) (first open) (build-list open)) inputs '()))))))

; A bare true would lose the conditions of the points, so they keep the equation for prove.
(define decide-formula
  (function (formula has-conditions)
    (define tidied (if has-conditions formula (tidy-formula formula)))
    (if has-conditions (list '== formula 0)
    (if (= tidied 0) true
    (if (contains-item '(1 -1) (find-sign tidied)) false
        (list '== tidied 0))))))

(document 'collinear "Geometry" "collinear(p, q, r, ...)" "Are the points on one line? With unknowns, the equation for it."
  '(("p, q, r, ..." "three points or more, or a list of points"))
  "unknown u; collinear([0, 0], [1, 1], [u, 2])")

(define math:collinear
  (function (arguments)
    (define points (list-point-arguments "collinear" arguments))
    (if (< (count-items points) 3) (fail "collinear needs three points or more"))
    (define start (first points))
    (define others (keep-items (function (point) (not (= point start))) (rest points)))
    (if (is-empty others) true
        (decide-test
          (map-items (function (point) (measure-raw-turn start (first others) point)) (rest others))
          points))))

; measure-turn without multiplying out: prove does that, and 0 == 0 says nothing.
(define measure-raw-turn
  (function (p q r)
    (subtract
      (multiply (subtract (get-x q) (get-x p)) (subtract (get-y r) (get-y p)))
      (multiply (subtract (get-y q) (get-y p)) (subtract (get-x r) (get-x p))))))

(document 'concyclic "Geometry" "concyclic(p, q, r, s, ...)" "Are the points on one circle, or on one line? With unknowns, the equation for it."
  '(("p, q, r, s, ..." "four points or more, or a list of points"))
  "concyclic([0, 0], [1, 0], [1, 1], [0, 1])")

(define math:concyclic
  (function (arguments)
    (define points (list-point-arguments "concyclic" arguments))
    (if (< (count-items points) 4) (fail "concyclic needs four points or more"))
    (define p (first points))
    (define build-row
      (function (point)
        (define arrow (subtract-points point p))
        (list (get-x arrow) (get-y arrow) (add (raise (get-x arrow) 2) (raise (get-y arrow) 2)))))
    (define fixed (list (build-row (get-second points)) (build-row (get-third points))))
    (decide-test
      (map-items (function (point) (compute-determinant (join-lists fixed (list (build-row point)))))
                 (rest (rest (rest points))))
      points)))

(define expect-two-lines
  (function (name left right)
    (map-items (function (straight) (convert-to-line (expect-straight name straight))) (list left right))))

(document 'are_parallel "Geometry" "are_parallel(left, right)" "Do two lines have the same direction? With unknowns, the equation for it."
  '(("left, right" "lines, segments or rays"))
  "are_parallel(line([0, 0], [1, 2]), line([3, 0], [4, 2]))")

(define math:are_parallel
  (function (left right)
    (define lines (expect-two-lines "are_parallel" left right))
    (define l (first lines))
    (define m (get-second lines))
    (decide-test
      (list (subtract (multiply (get-line-a l) (get-line-b m)) (multiply (get-line-b l) (get-line-a m))))
      (list left right))))

(document 'are_perpendicular "Geometry" "are_perpendicular(left, right)" "Do two lines meet at a right angle? With unknowns, the equation for it."
  '(("left, right" "lines, segments or rays"))
  "are_perpendicular(line([0, 0], [1, 2]), line([0, 0], [-2, 1]))")

(define math:are_perpendicular
  (function (left right)
    (define lines (expect-two-lines "are_perpendicular" left right))
    (define l (first lines))
    (define m (get-second lines))
    (decide-test
      (list (add (multiply (get-line-a l) (get-line-a m)) (multiply (get-line-b l) (get-line-b m))))
      (list left right))))

(document 'are_concurrent "Geometry" "are_concurrent(l, m, n)" "Do three lines meet in one point, or are they all parallel? With unknowns, the equation for it."
  '(("l, m, n" "lines, segments or rays"))
  "are_concurrent(line([0, 0], [1, 1]), line([0, 2], [2, 0]), line([1, 0], [1, 5]))")

(define math:are_concurrent
  (function (l m n)
    (define rows
      (map-items
        (function (straight) (rest (convert-to-line (expect-straight "are_concurrent" straight))))
        (list l m n)))
    (decide-test (list (compute-determinant rows)) (list l m n))))

(document 'is_on "Geometry" "is_on(p, shape)" "Is the point on the line, the circle or the border of the polygon? With unknowns, the equation for it."
  '(("p" "a point")
   ("shape" "a shape. With unknowns, a segment or a ray counts as its whole line"))
  "is_on([3, 4], circle([0, 0], 5))")

(define math:is_on
  (function (p shape)
    (expect-point "is_on" p)
    (if (is-call-to 'polygon shape)
        (do
          (define results (map-items (function (edge) (math:is_on p edge)) (list-polygon-edges shape)))
          (if (contains-item results true) true
          (if (has-item is-comparison results) (fail "is_on needs numbers for a polygon")
              false)))
    (if (is-call-to 'circle shape)
        (decide-test
          (list (subtract (add (raise (subtract (get-x p) (get-x (get-second shape))) 2)
                               (raise (subtract (get-y p) (get-y (get-second shape))) 2))
                          (get-third shape)))
          (list p shape))
    (if (is-straight shape)
        (if (not (is-within-straight p shape)) false
            (decide-test (list (measure-line-at (convert-to-line shape) p)) (list p shape)))
        (fail "is_on expects a point and a shape, got" (format-math shape)))))))
