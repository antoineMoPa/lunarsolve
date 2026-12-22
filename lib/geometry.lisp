; Constructions on points, lines, circles and polygons, see shapes.lisp. Everything stays exact,
; and coordinates can hold unknowns. geometry_measures.lisp has lengths,
; areas, equations, and tests like collinear.

(load "shapes.lisp")
(load "discrete.lisp")

; ---- Numbers ----

; 1, 0 or -1, also for constants like sqrt(2) - 1. nothing when an unknown decides.
(define find-sign
  (function (formula)
    (define tidied (tidy-formula formula))
    (if (not (is-empty (list-variables tidied))) nothing
        (do
          (define size (if (is-number tidied) tidied (approximate-formula tidied 30)))
          (if (not (is-number size)) nothing
          (if (and (not (is-number tidied)) (< (if (< size 0) (- size) size) 1/1000000000000)) 0
          (if (> size 0) 1 (if (< size 0) -1 0))))))))

(define build-square-root (function (formula) (tidy-formula (raise (tidy-formula formula) 1/2))))

(define add-points
  (function (p q) (build-list (combine-points add p q))))

(define scale-point
  (function (factor p) (build-list (map-items (function (item) (multiply factor item)) (rest p)))))

(define subtract-points (function (p q) (add-points p (scale-point -1 q))))

; The dot product of the arrows p -> q and p -> r.
(define measure-dot
  (function (p q r)
    (multiply-and-sum (combine-points subtract q p) (combine-points subtract r p))))

; ---- Lines ----

(define get-line-a get-second)
(define get-line-b get-third)
(define get-line-c (function (line) (get-item-at line 3)))

; Numbers become whole, without a common factor, and the first one that is not 0 is positive:
; the same line is always the same list.
(define build-line
  (function (a b c)
    (define parts (map-items tidy-formula (list a b c)))
    (if (has-item (function (part) (not (is-number part))) parts) (prepend 'line (divide-by-constant-part parts))
        (do
          (define denominator (math:lcm (map-items get-denominator parts)))
          (define whole (map-items (function (part) (* part denominator)) parts))
          (define divisor (math:gcd whole))
          (define leading (if (= (first whole) 0) (get-second whole) (first whole)))
          (define scale (/ (if (< leading 0) -1 1) divisor))
          (prepend 'line (map-items (function (part) (* part scale)) whole))))))

; With roots but no unknowns, b becomes 1 (or a, when b is 0): y == (sqrt(22)/5)*x + 1 reads
; better than both sides times a sum of roots.
(define divide-by-constant-part
  (function (parts)
    (define divisor (if (= (get-second parts) 0) (first parts) (get-second parts)))
    (define inverse
      (if (is-empty (fold-items (function (found part) (join-lists found (list-variables part))) '() parts))
          (invert-constant divisor) nothing))
    (if (= inverse nothing) parts
        (map-items (function (part) (tidy-formula (multiply part inverse))) parts))))

; 1/(r + w) = (r - w)/(r^2 - w^2), without roots below the bar when w^2 is a number. nothing
; for other constants.
(define invert-constant
  (function (constant)
    (if (= constant 0) nothing
    (if (is-number constant) (/ 1 constant)
        (do
          (define terms (list-terms constant))
          (define whole (sum-items (keep-items is-number terms)))
          (define root (sum-items (keep-items (function (term) (not (is-number term))) terms)))
          (define divisor (tidy-formula (subtract (multiply whole whole) (multiply root root))))
          (if (and (is-number divisor) (not (= divisor 0)))
              (tidy-formula (multiply (/ 1 divisor) (subtract whole root)))
              nothing))))))

(define build-line-through
  (function (p q)
    (build-line (subtract (get-y p) (get-y q)) (subtract (get-x q) (get-x p))
                (subtract (multiply (get-x p) (get-y q)) (multiply (get-x q) (get-y p))))))

; The line that a segment or a ray lies on.
(define convert-to-line
  (function (straight)
    (if (is-call-to 'line straight) straight
        (build-line-through (get-second straight) (get-third straight)))))

; a*x + b*y + c at a point: 0 on the line.
(define measure-line-at
  (function (line point)
    (add (add (multiply (get-line-a line) (get-x point)) (multiply (get-line-b line) (get-y point)))
         (get-line-c line))))

(define build-different-points-condition
  (function (p q)
    (list (measure-squared-distance p q)
          (join-texts (format-math p) " and " (format-math q) " are different"))))

(define expect-different-points
  (function (name p q)
    (expect-point name p)
    (expect-point name q)
    (if (= (measure-squared-distance p q) 0)
        (fail name "needs two different points, got" (format-math p) "twice"))))

(define build-straight
  (function (kind p q)
    (expect-different-points (format-value kind) p q)
    (note-conditions
      (if (= kind 'line) (build-line-through p q) (list kind p q))
      (list p q) (list (build-different-points-condition p q)))))

(document 'line "Geometry" "line(p, q)" "The line through two points. draw shows it, equation gives its equation."
  '(("p, q" "two points, like [0, 1]"))
  "line([0, 1], [2, 2])")

(define math:line (function (p q) (build-straight 'line p q)))

(document 'segment "Geometry" "segment(p, q)" "The segment between two points."
  '(("p, q" "two points, like [0, 1]"))
  "segment([0, 1], [2, 2])")

(define math:segment
  (function (p q)
    (if (and (is-space-point p) (is-space-point q))
        (if (= p q) (fail "segment needs two different points, got" (format-math p) "twice") (list 'segment p q))
        (build-straight 'segment p q))))

(document 'ray "Geometry" "ray(p, q)" "The half line that starts at p and goes through q."
  '(("p" "where it starts")
   ("q" "another point on it"))
  "ray([0, 0], [2, 1])")

(define math:ray (function (p q) (build-straight 'ray p q)))

; perpendicular(line, p) and perpendicular(p, line) are the same. Returns (line p).
(define read-line-and-point
  (function (name left right)
    (define is-swapped (is-point left))
    (define straight (expect-straight name (if is-swapped right left)))
    (list (convert-to-line straight) (expect-point name (if is-swapped left right)))))

(document 'perpendicular "Geometry" "perpendicular(line, p)" "The line through p at a right angle to line."
  '(("line" "a line, a segment or a ray")
   ("p" "a point"))
  "perpendicular(line([0, 0], [2, 1]), [0, 3])")

(define math:perpendicular
  (function (line p)
    (define parts (read-line-and-point "perpendicular" line p))
    (note-conditions (build-perpendicular (first parts) (get-second parts)) (list line p) '())))

(define build-perpendicular
  (function (line p)
    (define a (get-line-a line))
    (define b (get-line-b line))
    (build-line b (multiply -1 a) (subtract (multiply a (get-y p)) (multiply b (get-x p))))))

(document 'parallel "Geometry" "parallel(line, p)" "The line through p with the direction of line."
  '(("line" "a line, a segment or a ray")
   ("p" "a point"))
  "parallel(line([0, 0], [2, 1]), [0, 3])")

(define math:parallel
  (function (line p)
    (define parts (read-line-and-point "parallel" line p))
    (define a (get-line-a (first parts)))
    (define b (get-line-b (first parts)))
    (define point (get-second parts))
    (note-conditions
      (build-line a b (multiply -1 (add (multiply a (get-x point)) (multiply b (get-y point)))))
      (list line p) '())))

(document 'perpendicular_bisector "Geometry" "perpendicular_bisector(p, q)" "The line of the points that are as far from p as from q."
  '(("p, q" "two points"))
  "perpendicular_bisector([0, 0], [4, 2])")

(define math:perpendicular_bisector
  (function (p q)
    (expect-different-points "perpendicular_bisector" p q)
    (define middle (scale-point 1/2 (add-points p q)))
    (note-conditions (build-perpendicular (build-line-through p q) middle)
      (list p q) (list (build-different-points-condition p q)))))

(document 'angle_bisector "Geometry" "angle_bisector(p, vertex, q)" "The line that cuts the angle between vertex -> p and vertex -> q in two equal angles."
  '(("p" "a point on one side of the angle")
   ("vertex" "the corner of the angle")
   ("q" "a point on the other side"))
  "angle_bisector([4, 0], [0, 0], [0, 2])")

(define math:angle_bisector
  (function (p vertex q)
    (expect-different-points "angle_bisector" p vertex)
    (expect-different-points "angle_bisector" q vertex)
    (define length-p (build-square-root (measure-squared-distance p vertex)))
    (define length-q (build-square-root (measure-squared-distance q vertex)))
    ; Both arrows get the same length, then their sum points along the bisector.
    (define direction
      (add-points (scale-point length-q (subtract-points p vertex))
                  (scale-point length-p (subtract-points q vertex))))
    (define end (tidy-point (add-points vertex direction)))
    (note-conditions
      (if (= (measure-squared-distance end vertex) 0)
          (build-perpendicular (build-line-through p q) vertex)
          (build-line-through vertex end))
      (list p vertex q)
      (list (build-different-points-condition p vertex) (build-different-points-condition q vertex)))))

; ---- Circles ----

(document 'circle "Geometry" "circle(center, radius) or circle(p, q, r)" "A circle: from its center and radius, or through three points."
  '(("center" "a point")
   ("radius" "a length. A point works too: the circle then passes through it")
   ("p, q, r" "three points of the circle"))
  "circle([0, 0], [4, 0], [1, 3])")

(define math:circle
  (function (arguments)
    (define count (count-items arguments))
    (if (= count 3) (build-circle-through arguments)
    (if (not (= count 2)) (fail "circle expects a center and a radius, or three points")
        (do
          (define center (expect-point "circle" (first arguments)))
          (define size (get-second arguments))
          (if (is-point size)
              (do (expect-different-points "circle" center size)
                  (note-conditions (list 'circle center (measure-squared-distance center size)) arguments '()))
          (if (or (not (is-formula size)) (= (find-sign size) -1) (= (find-sign size) 0))
              (fail "circle expects a radius above 0, got" (format-math size))
              (note-conditions (list 'circle center (tidy-formula (raise size 2))) arguments '()))))))))

(define build-circle-through
  (function (points)
    (define center (math:circumcenter (first points) (get-second points) (get-third points)))
    (note-conditions
      (list 'circle center
        (if (= (first points) center) 0 (measure-squared-distance center (first points))))
      (prepend center points) '())))

; ---- Polygons ----

(document 'polygon "Geometry" "polygon(p, q, r, ...)" "A polygon, from its corners in order. polygon(a, b, c) is a triangle."
  '(("p, q, r, ..." "three points or more, or one list of points"))
  "polygon([0, 0], [4, 0], [1, 3])")

(define math:polygon
  (function (arguments)
    (define points (list-point-arguments "polygon" arguments))
    (if (< (count-items points) 3) (fail "polygon needs three points or more"))
    (note-conditions (prepend 'polygon points) points '())))

; (polygon a b c) -> ((segment a b) (segment b c) (segment c a)). A corner that repeats gives no edge.
(define list-polygon-edges
  (function (polygon)
    (define corners (rest polygon))
    (define edges
      (combine-items (function (p q) (list 'segment p q))
                     corners (join-lists (rest corners) (list (first corners)))))
    (keep-items (function (edge) (not (= (get-second edge) (get-third edge)))) edges)))

; ---- Points ----

(document 'midpoint "Geometry" "midpoint(p, q)" "The point halfway between p and q."
  '(("p, q" "two points, of the plane or of space"))
  "midpoint([0, 0], [3, 2])")

(define math:midpoint
  (function (p q)
    (expect-any-point "midpoint" p)
    (expect-any-point "midpoint" q)
    (note-conditions (tidy-point (scale-point 1/2 (add-points p q))) (list p q) '())))

(document 'centroid "Geometry" "centroid(p, q, r, ...)" "The mean of points: where the medians of a triangle meet. The center of mass of a polygon's area."
  '(("p, q, r, ..." "points, a list of points, or one polygon"))
  "centroid([0, 0], [4, 0], [1, 3])")

(define math:centroid
  (function (arguments)
    (if (and (= (count-items arguments) 1) (is-call-to 'polygon (first arguments)))
        (find-polygon-centroid (first arguments))
        (do
          (define points (list-point-arguments "centroid" arguments))
          (if (is-empty points) (fail "centroid needs points"))
          (define total (fold-items add-points '([] 0 0) points))
          (note-conditions (tidy-point (scale-point (/ 1 (count-items points)) total)) points '())))))

; The cross product of two corners weighs each edge.
(define measure-corner-cross
  (function (p q) (subtract (multiply (get-x p) (get-y q)) (multiply (get-x q) (get-y p)))))

(define measure-signed-double-area
  (function (polygon)
    (tidy-formula
      (sum-items
        (map-items (function (edge) (measure-corner-cross (get-second edge) (get-third edge)))
                   (list-polygon-edges polygon))))))

(define find-polygon-centroid
  (function (polygon)
    (define double-area (measure-signed-double-area polygon))
    (if (= double-area 0) (fail "centroid needs a polygon with an area above 0"))
    (define total
      (fold-items
        (function (sum edge)
          (define p (get-second edge))
          (define q (get-third edge))
          (add-points sum (scale-point (measure-corner-cross p q) (add-points p q))))
        '([] 0 0) (list-polygon-edges polygon)))
    (note-conditions
      (tidy-point (build-point (divide (tidy-formula (get-x total)) (multiply 3 double-area))
                               (divide (tidy-formula (get-y total)) (multiply 3 double-area))))
      (list polygon) (list (list double-area "the area of the polygon is not 0")))))

(define build-triangle-condition
  (function (p q r)
    (list (measure-turn p q r)
          (join-texts (format-math p) ", " (format-math q) ", " (format-math r) " are not on one line"))))

(define expect-triangle
  (function (name p q r)
    (map-items (function (point) (expect-point name point)) (list p q r))
    (if (= (find-sign (measure-turn p q r)) 0)
        (fail name "needs a triangle, and these three points are on one line"))))

(document 'circumcenter "Geometry" "circumcenter(p, q, r)" "The center of the circle through three points."
  '(("p, q, r" "the corners of a triangle"))
  "circumcenter([0, 0], [4, 0], [1, 3])")

(define math:circumcenter
  (function (p q r)
    (expect-triangle "circumcenter" p q r)
    (note-conditions (find-circumcenter p q r) (list p q r) (list (build-triangle-condition p q r)))))

(define find-circumcenter
  (function (p q r)
    ; Seen from p, which keeps the formulas short.
    (define u (subtract-points q p))
    (define v (subtract-points r p))
    (define size-u (measure-squared-distance p q))
    (define size-v (measure-squared-distance p r))
    (define divisor (multiply 2 (measure-turn p q r)))
    (define place
      (function (start above) (math:simplify (add start (divide (tidy-formula above) divisor)))))
    (build-point
      (place (get-x p) (subtract (multiply size-u (get-y v)) (multiply size-v (get-y u))))
      (place (get-y p) (subtract (multiply size-v (get-x u)) (multiply size-u (get-x v)))))))

(document 'orthocenter "Geometry" "orthocenter(p, q, r)" "Where the three altitudes of a triangle meet."
  '(("p, q, r" "the corners of a triangle"))
  "orthocenter([0, 0], [4, 0], [1, 3])")

(define math:orthocenter
  (function (p q r)
    (expect-triangle "orthocenter" p q r)
    ; Euler: orthocenter = p + q + r - 2*circumcenter.
    (define sum (add-points p (add-points q r)))
    (note-conditions (tidy-point (subtract-points sum (scale-point 2 (find-circumcenter p q r))))
      (list p q r) (list (build-triangle-condition p q r)))))

(document 'incenter "Geometry" "incenter(p, q, r)" "The center of the circle that touches the three sides of a triangle from inside."
  '(("p, q, r" "the corners of a triangle"))
  "incenter([0, 0], [4, 0], [0, 3])")

(define math:incenter
  (function (p q r)
    (expect-triangle "incenter" p q r)
    ; Each corner weighs as much as the side across from it is long.
    (define weights
      (map-items build-square-root
        (list (measure-squared-distance q r) (measure-squared-distance r p) (measure-squared-distance p q))))
    (define total
      (fold-items add-points '([] 0 0) (combine-items scale-point weights (list p q r))))
    (note-conditions
      (tidy-point (scale-point (raise (tidy-formula (sum-items weights)) -1) total))
      (list p q r) (list (build-triangle-condition p q r)))))

(document 'foot "Geometry" "foot(p, line)" "The point of line closest to p: the foot of the perpendicular."
  '(("p" "a point")
   ("line" "a line. For a segment or a ray, the line it lies on"))
  "foot([0, 3], line([0, 0], [2, 1]))")

(define math:foot
  (function (p line)
    (define parts (read-line-and-point "foot" p line))
    (note-conditions (find-foot (first parts) (get-second parts)) (list p line) '())))

(define measure-line-size
  (function (line) (tidy-formula (add (raise (get-line-a line) 2) (raise (get-line-b line) 2)))))

(define find-foot
  (function (line p)
    (define factor (divide (tidy-formula (measure-line-at line p)) (measure-line-size line)))
    (tidy-point (subtract-points p (scale-point factor (build-point (get-line-a line) (get-line-b line)))))))

; ---- Intersections ----

(document 'intersect "Geometry" "intersect(left, right)" "What two sets share, or where two shapes meet. Two lines, segments or rays give a point, or [] when they do not meet. With a circle or a polygon, a list of points."
  '(("left, right" "sets, or lines, segments, rays, circles and polygons"))
  "intersect(line([0, 0], [1, 1]), circle([0, 0], 2))")

(define math:intersect
  (function (left right)
    (if (or (is-set left) (is-set right)) (return (intersect-sets left right)))
    (if (not (is-shape left)) (fail "intersect expects two shapes, got" (format-math left)))
    (if (not (is-shape right)) (fail "intersect expects two shapes, got" (format-math right)))
    (if (and (is-straight left) (is-straight right)) (intersect-straights left right)
        (note-conditions (build-list (list-common-points left right)) (list left right) '()))))

(define intersect-straights
  (function (left right)
    (define l (convert-to-line left))
    (define m (convert-to-line right))
    (define cross
      (function (u v) (tidy-formula (subtract (multiply (first u) (get-second v)) (multiply (get-second u) (first v))))))
    (define divisor (cross (rest l) (rest m)))
    (if (= divisor 0)
        (if (= l m) (fail "intersect found no single point: both are on the same line") '([]))
        (do
          (define point
            (tidy-point
              (build-point (divide (cross (rest (rest l)) (rest (rest m))) divisor)
                           (divide (cross (list (get-line-c l) (get-line-a l)) (list (get-line-c m) (get-line-a m))) divisor))))
          (if (and (is-within-straight point left) (is-within-straight point right))
              (note-conditions point (list left right) (list (list divisor "the lines are not parallel")))
              '([]))))))

; For a point that is on the line of straight: is it between the ends? With unknowns that is
; not decided, and the point counts.
(define is-within-straight
  (function (point straight)
    (if (is-call-to 'line straight) true
    (if (is-call-to 'segment straight)
        (not (= (find-sign (measure-dot point (get-second straight) (get-third straight))) 1))
        (not (= (find-sign (measure-dot (get-second straight) (get-third straight) point)) -1))))))

(define list-common-points
  (function (left right)
    (if (is-call-to 'polygon left)
        (fold-items (function (found edge) (add-new-points found (list-common-points edge right)))
                    '() (list-polygon-edges left))
    (if (is-call-to 'polygon right) (list-common-points right left)
    (if (is-call-to 'circle left)
        (if (is-call-to 'circle right) (intersect-circles left right) (list-common-points right left))
    (if (is-call-to 'circle right)
        (keep-items (function (point) (is-within-straight point left))
                    (intersect-line-and-circle (convert-to-line left) right))
        ; Two edges on one line share no single point.
        (if (= (convert-to-line left) (convert-to-line right)) '()
            (do (define point (intersect-straights left right))
                (if (is-point point) (list point) '())))))))))

(define add-new-points
  (function (known points)
    (join-lists known (keep-items (function (point) (not (contains-item known point))) points))))

(define intersect-line-and-circle
  (function (line circle)
    (define center (get-second circle))
    (define size (measure-line-size line))
    ; How much of the line is inside, squared, times size.
    (define room
      (tidy-formula (subtract (multiply (get-third circle) size) (raise (measure-line-at line center) 2))))
    (define middle (find-foot line center))
    (define sign (find-sign room))
    (if (= sign -1) '()
    (if (= sign 0) (list middle)
        (do
          (define factor (divide (build-square-root room) size))
          (define step (scale-point factor (build-point (get-line-b line) (multiply -1 (get-line-a line)))))
          (list (tidy-point (subtract-points middle step)) (tidy-point (add-points middle step))))))))

; Subtracting their equations leaves the line through the common points.
(define intersect-circles
  (function (left right)
    (define p (get-second left))
    (define q (get-second right))
    (if (= (measure-squared-distance p q) 0)
        (if (= (get-third left) (get-third right))
            (fail "intersect found no single point: both are the same circle") '())
        (do
          (define square-sum (function (point) (add (raise (get-x point) 2) (raise (get-y point) 2))))
          (define line
            (build-line (multiply 2 (subtract (get-x q) (get-x p))) (multiply 2 (subtract (get-y q) (get-y p)))
              (add (subtract (square-sum p) (square-sum q)) (subtract (get-third right) (get-third left)))))
          (intersect-line-and-circle line left)))))

(document 'tangents "Geometry" "tangents(p, circle)" "The lines through p that touch the circle: two from outside, one from a point on it, none from inside."
  '(("p" "a point")
   ("circle" "a circle"))
  "draw(circle([0, 0], 1), tangents([2, 1], circle([0, 0], 1)))")

(define math:tangents
  (function (p circle)
    (expect-point "tangents" p)
    (expect-circle "tangents" circle)
    (define center (get-second circle))
    (define outside (find-sign (subtract (measure-squared-distance p center) (get-third circle))))
    (note-conditions
      (build-list
        (if (= outside -1) '()
        (if (= outside 0) (list (build-perpendicular (build-line-through center p) p))
            ; The points of contact see p and the center at a right angle.
            (do
              (define middle (scale-point 1/2 (add-points p center)))
              (define helper (list 'circle middle (measure-squared-distance middle center)))
              (map-items (function (contact) (build-line-through p contact)) (intersect-circles helper circle))))))
      (list p circle) '())))

; ---- Moving shapes ----

; Moves each point of a shape, or of a list of shapes. factor is what lengths are multiplied by.
(define move-shape
  (function (name value move factor)
    (define move-part (function (part) (move-shape name part move factor)))
    (note-conditions
      (if (is-any-point value) (tidy-point (move value))
      (if (is-math-list value) (prepend '[] (map-items move-part (rest value)))
      (if (not (is-shape value)) (fail name "expects a point or a shape, got" (format-math value))
      (if (is-call-to 'circle value)
          (list 'circle (tidy-point (move (get-second value)))
                (tidy-formula (multiply (get-third value) (raise factor 2))))
      (if (is-call-to 'line value)
          (do
            (define start (find-foot value '([] 0 0)))
            (define end (add-points start (build-point (get-line-b value) (multiply -1 (get-line-a value)))))
            (build-line-through (tidy-point (move start)) (tidy-point (move end))))
          (prepend (first value) (map-items move-part (rest value))))))))
      (list value) '())))

(document 'translate "Geometry" "translate(shape, arrow)" "Moves a shape without turning it."
  '(("shape" "a point, a shape or a list of them")
   ("arrow" "how far to go, like [3, 0], or [3, 0, 1] in space"))
  "translate(circle([0, 0], 1), [3, 0])")

(define math:translate
  (function (shape arrow)
    (expect-any-point "translate" arrow)
    (move-shape "translate" shape (function (point) (add-points point arrow)) 1)))

(document 'rotate "Geometry" "rotate(shape, angle, center, axis)" "Turns a shape counterclockwise around center. In space, about an axis through center."
  '(("shape" "a point, a shape or a list of them")
   ("angle" "in radians, like pi/3")
   ("center" "the point that stays in place")
   ("axis" "for points of space only: a direction like [0, 0, 1]"))
  "rotate([2, 0], pi/3, [0, 0])")

(define math:rotate
  (function (shape angle center axis)
    (if (not (= axis nothing)) (return (rotate-in-space shape angle center axis)))
    (if (is-space-point center)
        (fail "rotate in space needs an axis too, like rotate([1, 0, 0], pi/2, [0, 0, 0], [0, 0, 1])"))
    (expect-point "rotate" center)
    (define cosine (math:cos angle))
    (define sine (math:sin angle))
    (move-shape "rotate" shape
      (function (point)
        (define arrow (subtract-points point center))
        (add-points center
          (build-point (subtract (multiply cosine (get-x arrow)) (multiply sine (get-y arrow)))
                       (add (multiply sine (get-x arrow)) (multiply cosine (get-y arrow))))))
      1)))

(define rotate-in-space
  (function (shape angle center axis)
    (if (not (is-space-point center))
        (fail "rotate about an axis needs a center like [0, 0, 0], got" (format-math center)))
    (define turn (build-matrix (build-rotation-rows "rotate" axis angle)))
    (move-shape "rotate" shape
      (function (point) (add-points center (multiply turn (subtract-points point center)))) 1)))

(document 'reflect "Geometry" "reflect(shape, mirror)" "The mirror image of a shape."
  '(("shape" "a point, a shape or a list of them")
   ("mirror" "a line, or a point to turn halfway around"))
  "reflect([0, 3], line([0, 0], [1, 1]))")

(define math:reflect
  (function (shape mirror)
    (define find-middle
      (if (is-any-point mirror) (function (point) mirror)
          (do (define line (convert-to-line (expect-straight "reflect" mirror)))
              (function (point) (find-foot line point)))))
    (move-shape "reflect" shape
      (function (point) (subtract-points (scale-point 2 (find-middle point)) point)) 1)))

(document 'scale "Geometry" "scale(shape, factor, center)" "Makes a shape larger or smaller, seen from center."
  '(("shape" "a point, a shape or a list of them")
   ("factor" "2 doubles every length")
   ("center" "the point that stays in place"))
  "scale(circle([1, 0], 1), 2, [0, 0])")

(define math:scale
  (function (shape factor center)
    (expect-any-point "scale" center)
    (if (= (find-sign (expect-formula factor)) 0) (fail "scale needs a factor other than 0"))
    (move-shape "scale" shape
      (function (point) (add-points center (scale-point factor (subtract-points point center)))) factor)))

(load "geometry_measures.lisp")
