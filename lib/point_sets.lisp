; Convex hull, point in polygon, Delaunay triangles and Voronoi cells, on exact points.
;
; These ask for the sign of a determinant at each step, so the coordinates must be numbers. All
; points first move to whole numbers on one common grid: signs stay exact, and no fraction grows.
; A grid point is a list (number x y height point):
;   number   1, 2, 3... from left to right, and from bottom to top for points with the same x
;   height   x^2 + y^2, see "Delaunay triangles" below
;   point    the point as the program wrote it, for the result

(load "shapes.lisp")
(load "geometry.lisp")

; ---- Numbers ----

; Arithmetic on numbers from approx(...) rounds its results, which can flip a sign. Rebuilding
; the number from its two parts drops the approximate mark, and keeps the value.
(define remove-approximate-mark
  (function (number)
    (if (is-approximate number) (/ (get-numerator number) (get-denominator number)) number)))

(define read-exact-number
  (function (name value)
    (if (not (is-number value))
        (fail name "needs numbers, got" (join-texts (format-math value)
          ". Give unknowns a value, and turn roots and pi into decimals with approx(...)")))
    (remove-approximate-mark value)))

; The first approximate coordinate, or 0.
(define find-approximate-coordinate
  (function (points)
    (while (not (is-empty points))
      (define x (get-x (first points)))
      (define y (get-y (first points)))
      (if (is-approximate x) (return x))
      (if (is-approximate y) (return y))
      (set points (rest points)))
    0))

; What is calculated from approximate points prints as decimals too. Exact points change nothing.
(define build-point-like
  (function (example x y)
    (define zero (- example example))
    (build-point (+ x zero) (+ y zero))))

; ---- The grid ----

(define find-smallest-number
  (function (numbers)
    (fold-items (function (best number) (if (< number best) number best)) (first numbers) (rest numbers))))

(define find-largest-number
  (function (numbers)
    (fold-items (function (best number) (if (> number best) number best)) (first numbers) (rest numbers))))

; The smallest number that makes all of them whole.
(define find-common-denominator
  (function (numbers)
    (fold-items
      (function (common number)
        (define scaled (get-denominator (* common number)))
        (if (= scaled 1) common (* common scaled)))
      1 numbers)))

; Takes sorted pairs (key coordinates). Equal points have equal keys: only the first one stays.
(define number-different-points
  (function (sorted)
    (define numbered '())
    (define last-key nothing)
    (while (not (is-empty sorted))
      (define pair (first sorted))
      (if (not (= (first pair) last-key))
          (do (set numbered (prepend (prepend (+ (count-items numbered) 1) (get-second pair)) numbered))
              (set last-key (first pair))))
      (set sorted (rest sorted)))
    (reverse-items numbered)))

; Returns (scale left bottom grid-points): x = (left + grid x) / scale. The grid points are sorted
; as described above, without duplicates. The grid starts at the corner of the points, which keeps its
; numbers small. Fails when there are more than limit points.
(define place-points-on-grid
  (function (name points limit)
    (if (is-empty points) (fail name "needs points, like [[0, 0], [1, 0], [0, 1]]"))
    (if (> (count-items points) limit)
        (fail name "takes at most" limit "points, got" (count-items points)))
    (define xs (map-items (function (point) (read-exact-number name (get-x point))) points))
    (define ys (map-items (function (point) (read-exact-number name (get-y point))) points))
    (define scale (find-common-denominator ys))
    (set scale (* scale (find-common-denominator (map-items (function (x) (* x scale)) xs))))
    (define left (* scale (find-smallest-number xs)))
    (define bottom (* scale (find-smallest-number ys)))
    (define height (+ 1 (- (* scale (find-largest-number ys)) bottom)))
    (define placed '())
    (while (not (is-empty points))
      (define x (- (* scale (first xs)) left))
      (define y (- (* scale (first ys)) bottom))
      (set placed
        ; The key sorts by x first, because height is more than any difference in y.
        (prepend (list (+ (* x height) y) (list x y (+ (* x x) (* y y)) (first points))) placed))
      (set xs (rest xs))
      (set ys (rest ys))
      (set points (rest points)))
    (list scale left bottom
      (number-different-points
        (sort-items (function (a b) (< (first a) (first b))) placed)))))

(define get-grid-points (function (grid) (get-third (rest grid))))
(define get-original-point (function (point) (get-third (rest (rest point)))))

; Above 0 when the grid points p, q, r turn counterclockwise, 0 when they are on one line.
(define measure-grid-turn
  (function (p q r)
    (define from (rest p))
    (define middle (rest q))
    (define to (rest r))
    (define x (first from))
    (define y (get-second from))
    (- (* (- (first middle) x) (- (get-second to) y))
       (* (- (get-second middle) y) (- (first to) x)))))

; ---- Convex hull ----

(define hull-point-limit 10000)

; Walks along sorted points and keeps the left turns. Returns the chain from its end to its start.
(define build-hull-chain
  (function (points)
    (define chain '())
    (while (not (is-empty points))
      (define point (first points))
      (while (and (> (count-items chain) 1)
                  (<= (measure-grid-turn (get-second chain) (first chain) point) 0))
        (set chain (rest chain)))
      (set chain (prepend point chain))
      (set points (rest points)))
    chain))

(document 'convex_hull "Geometry" "convex_hull(points)" "The smallest convex polygon around the points, counterclockwise from the leftmost corner. Points on one line give a segment. Also convex_hull(a, b, c, ...)."
  '(("points" "a list of points with number coordinates"))
  "convex_hull([[0, 0], [4, 0], [2, 1], [4, 3], [0, 3]])")

(define math:convex_hull
  (function (arguments)
    (define points
      (get-grid-points
        (place-points-on-grid "convex_hull" (list-point-arguments "convex_hull" arguments) hull-point-limit)))
    (if (= (count-items points) 1) (fail "convex_hull needs at least 2 different points"))
    (define lower (build-hull-chain points))
    (define upper (build-hull-chain (reverse-items points)))
    ; Each chain ends where the other one starts.
    (define corners
      (map-items get-original-point
        (reverse-items (join-lists (rest upper) (rest lower)))))
    (prepend (if (= (count-items corners) 2) 'segment 'polygon) corners)))

; ---- Point in polygon ----

; Follows a ray from the point to the right: it crosses the border an odd number of times when
; the point is inside. An edge holds its lower end and not its upper end, so that a ray through a
; corner counts once.
(define is-in-corners
  (function (x y corners)
    (define is-within false)
    ; The last corner, where the closing edge starts.
    (define last (fold-items (function (found corner) corner) nothing corners))
    (define from-x (first last))
    (define from-y (get-second last))
    (while (not (is-empty corners))
      (define to-x (first (first corners)))
      (define to-y (get-second (first corners)))
      (define turn (- (* (- to-x from-x) (- y from-y)) (* (- to-y from-y) (- x from-x))))
      (if (and (= turn 0)
               (<= (* (- x from-x) (- x to-x)) 0)
               (<= (* (- y from-y) (- y to-y)) 0))
          (return true))
      (if (not (= (> from-y y) (> to-y y)))
          (if (= (> turn 0) (> to-y from-y)) (set is-within (not is-within))))
      (set from-x to-x)
      (set from-y to-y)
      (set corners (rest corners)))
    is-within))

(document 'inside "Geometry" "inside(point, shape)" "True when the point is in the polygon or the circle. A point on the border counts as inside."
  '(("point" "a point with number coordinates") ("shape" "a polygon, convex or not, or a circle"))
  "inside([1, 1], convex_hull([0, 0], [4, 0], [0, 4]))")

(define math:inside
  (function (point shape)
    (define read-coordinates
      (function (point)
        (list (read-exact-number "inside" (get-x point)) (read-exact-number "inside" (get-y point)))))
    (define at (read-coordinates (expect-point "inside" point)))
    (define x (first at))
    (define y (get-second at))
    (if (is-call-to 'polygon shape)
        (is-in-corners x y (map-items read-coordinates (rest shape)))
    (if (is-call-to 'circle shape)
        (do
          (define center (read-coordinates (get-second shape)))
          (define across (- x (first center)))
          (define up (- y (get-second center)))
          (<= (+ (* across across) (* up up)) (read-exact-number "inside" (get-third shape))))
        (fail "inside expects a polygon or a circle, got" (format-math shape))))))

; ---- Delaunay triangles ----
; Lift each point to height x^2 + y^2. The circle through three points becomes the plane through
; the lifted points, and a point is inside the circle when it is lifted below that plane. So each
; triangle keeps its plane, and the test of a point takes three products.
;
; The points arrive from left to right, so each one lands outside the hull of those before it. It
; replaces the triangles whose circle holds it by triangles from itself to the border of the hole.
; Outside each hull edge is an outer triangle, with the plane that is 0 on the line of the edge:
; a new point is "in its circle" when it sees the edge.
;
; A triangle whose circle ends left of the new point can never change again. It leaves the open
; triangles, so each point only looks at the few that are near the sweep.
;
; A triangle is (a b c d reach corners): a*x + b*y + c*height + d is below 0 for the points in its
; circle. Its c is twice its area, and 0 for an outer triangle. reach is the squared radius times
; (2c)^2. corners is (p q r) counterclockwise, or (p q) for an outer triangle on the left of the
; hull edge from p to q.

(define triangle-point-limit 1000)

(define build-triangle
  (function (p q r)
    (define at (rest p))
    (define x (first at))
    (define y (get-second at))
    (define z (get-third at))
    (define to-q (rest q))
    (define qx (- (first to-q) x))
    (define qy (- (get-second to-q) y))
    (define qz (- (get-third to-q) z))
    (define to-r (rest r))
    (define rx (- (first to-r) x))
    (define ry (- (get-second to-r) y))
    (define rz (- (get-third to-r) z))
    (define a (- (* qy rz) (* qz ry)))
    (define b (- (* qz rx) (* qx rz)))
    (define c (- (* qx ry) (* qy rx)))
    (define d (- 0 (* a x) (* b y) (* c z)))
    (list a b c d (- (+ (* a a) (* b b)) (* 4 c d)) (list p q r))))

(define build-outer-triangle
  (function (p q)
    (define x (get-second p))
    (define y (get-third p))
    (define a (- y (get-third q)))
    (define b (- (get-second q) x))
    (list a b 0 (- 0 (* a x) (* b y)) 0 (list p q))))

(define get-triangle-corners (function (triangle) (get-third (rest (rest (rest triangle))))))
(define is-outer-triangle (function (triangle) (= (get-third triangle) 0)))


; Each border edge of a triangle, counterclockwise: (code opposite-code p q). Both codes hold the
; numbers of p and q, so the same edge of the triangle on its other side has them swapped. The
; sides of an outer triangle go to infinity, written as nothing.
(define build-edge
  (function (base p q)
    (define from (if (= p nothing) 0 (first p)))
    (define to (if (= q nothing) 0 (first q)))
    (list (+ (* base from) to) (+ (* base to) from) p q)))

(define list-triangle-edges
  (function (base triangle)
    (define corners (get-triangle-corners triangle))
    (define p (first corners))
    (define q (get-second corners))
    (if (is-outer-triangle triangle)
        (list (build-edge base q p) (build-edge base p nothing) (build-edge base nothing q))
        (do
          (define r (get-third corners))
          (list (build-edge base p q) (build-edge base q r) (build-edge base r p))))))

(define has-edge-code
  (function (edges code)
    (while (not (is-empty edges))
      (if (= (first (first edges)) code) (return true))
      (set edges (rest edges)))
    false))

; The removed triangles make one hole around the new point. An edge between two of them is listed
; from both sides, and the others are the border of the hole.
(define fill-hole
  (function (base removed point open)
    (define edges
      (fold-items
        (function (found triangle) (join-lists (list-triangle-edges base triangle) found)) '() removed))
    (define remaining edges)
    (while (not (is-empty remaining))
      (define edge (rest (first remaining)))
      (if (not (has-edge-code edges (first edge)))
          (do
            (define p (get-second edge))
            (define q (get-third edge))
            (set open
              (prepend
                (if (= q nothing) (build-outer-triangle p point)
                (if (= p nothing) (build-outer-triangle point q)
                    (build-triangle p q point)))
                open))))
      (set remaining (rest remaining)))
    open))

; The points that start the list on one line, and the first point off that line, make a fan of
; triangles. Returns (triangles points-left), or nothing when all points are on one line.
(define build-first-fan
  (function (points)
    (define start (first points))
    (define next (get-second points))
    (define chain (list next start))
    (set points (rest (rest points)))
    (while (and (not (is-empty points)) (= (measure-grid-turn start next (first points)) 0))
      (set chain (prepend (first points) chain))
      (set points (rest points)))
    (if (is-empty points) (return nothing))
    (define apex (first points))
    ; Ordered so that apex is on the left of the chain.
    (if (> (measure-grid-turn start next apex) 0) (set chain (reverse-items chain)))
    (define triangles (list (build-outer-triangle apex (first chain))))
    (while (> (count-items chain) 1)
      (define p (first chain))
      (define q (get-second chain))
      (set triangles
        (prepend (build-triangle p q apex) (prepend (build-outer-triangle p q) triangles)))
      (set chain (rest chain)))
    (list (prepend (build-outer-triangle (first chain) apex) triangles) (rest points))))

; The Delaunay triangles of sorted grid points, or nothing when all points are on one line.
(define triangulate-grid-points
  (function (points)
    (if (< (count-items points) 3) (return nothing))
    (define base (+ (count-items points) 1))
    (define fan (build-first-fan points))
    (if (= fan nothing) (return nothing))
    (define open (first fan))
    (define closed '())
    (set points (get-second fan))
    (while (not (is-empty points))
      (define point (first points))
      (define x (get-second point))
      (define y (get-third point))
      (define z (get-third (rest point)))
      (define kept '())
      (define removed '())
      (while (not (is-empty open))
        (define triangle (first open))
        (define a (first triangle))
        (define after-a (rest triangle))
        (define after-b (rest after-a))
        (define c (first after-b))
        (define after-c (rest after-b))
        (if (< (+ (* a x) (* (first after-a) y) (* c z) (first after-c)) 0)
            (set removed (prepend triangle removed))
            (do
              ; 2c times the distance from the center of the circle to x.
              (define across (+ (* 2 c x) a))
              (if (and (> c 0) (>= across 0) (>= (* across across) (get-second after-c)))
                  (set closed (prepend triangle closed))
                  (set kept (prepend triangle kept)))))
        (set open (rest open)))
      (set open (fill-hole base removed point kept))
      (set points (rest points)))
    (keep-items (function (triangle) (not (is-outer-triangle triangle))) (join-lists open closed))))

; Starts a triangle at its leftmost corner, so that it has one way to be written.
(define rotate-to-first-corner
  (function (corners)
    (define p (first corners))
    (define q (get-second corners))
    (define r (get-third corners))
    (if (and (< (first p) (first q)) (< (first p) (first r))) corners
    (if (< (first q) (first r)) (list q r p) (list r p q)))))

; The items of sorted pairs (key item).
(define sort-by-key
  (function (pairs)
    (map-items get-second (sort-items (function (a b) (< (first a) (first b))) pairs))))

(document 'delaunay "Geometry" "delaunay(points)" "The Delaunay triangles of the points: no point is inside the circle through the corners of a triangle. When 4 or more points share a circle, it picks one of the possible cuts."
  '(("points" "a list of at least 3 points with number coordinates, not all on one line"))
  "delaunay([[0, 0], [4, 0], [1, 2], [4, 4]])")

(define math:delaunay
  (function (points)
    (define placed
      (get-grid-points
        (place-points-on-grid "delaunay" (list-point-arguments "delaunay" (list points)) triangle-point-limit)))
    (if (< (count-items placed) 3) (fail "delaunay needs at least 3 different points"))
    (define triangles (triangulate-grid-points placed))
    (if (= triangles nothing)
        (fail "delaunay needs points that are not all on one line, these make no triangle"))
    (define base (+ (count-items placed) 1))
    (build-list
      (sort-by-key
        (map-items
          (function (triangle)
            (define corners (rotate-to-first-corner (get-triangle-corners triangle)))
            (list
              (+ (* base (+ (* base (first (first corners))) (first (get-second corners))))
                 (first (get-third corners)))
              (prepend 'polygon (map-items get-original-point corners))))
          triangles)))))

; ---- Voronoi edges ----
; The corners of the Voronoi cells are the centers of the Delaunay circles. Two triangles that
; share an edge give the Voronoi edge between their centers, and a hull edge gives a ray.

; a*x + b*y + c == 0 for the points at the same distance from p and q. Approximate numbers stay
; as they are, because build-line would turn them into whole numbers with all their digits.
(define build-bisector-line
  (function (example p q)
    (define a (* 2 (- (first q) (first p))))
    (define b (* 2 (- (get-second q) (get-second p))))
    (define c (- (+ (* (first p) (first p)) (* (get-second p) (get-second p)))
                 (* (first q) (first q)) (* (get-second q) (get-second q))))
    (if (not (is-approximate example)) (return (build-line a b c)))
    (define zero (- example example))
    (list 'line (+ a zero) (+ b zero) (+ c zero))))

; Sorted points on one line: their cells are strips, with a line between two neighbors.
(define list-strip-borders
  (function (example points)
    (define read-place
      (function (point)
        (define place (get-original-point point))
        (list (remove-approximate-mark (get-x place)) (remove-approximate-mark (get-y place)))))
    (define lines '())
    (while (> (count-items points) 1)
      (set lines
        (prepend
          (build-bisector-line example (read-place (first points)) (read-place (get-second points)))
          lines))
      (set points (rest points)))
    (reverse-items lines)))

; Each edge of each triangle, as a pair (key (key p q center)). The two sides of an edge have the
; same key.
(define list-edges-with-centers
  (function (base grid example triangles)
    (define scale (first grid))
    (define edges '())
    (while (not (is-empty triangles))
      (define triangle (first triangles))
      (define double-c (* 2 (get-third triangle)))
      (define center
        (build-point-like example
          (/ (- (get-second grid) (/ (first triangle) double-c)) scale)
          (/ (- (get-third grid) (/ (get-second triangle) double-c)) scale)))
      (define sides (list-triangle-edges base triangle))
      (while (not (is-empty sides))
        (define side (first sides))
        (define key
          (if (< (first side) (get-second side)) (first side) (get-second side)))
        (set edges (prepend (list key (list key (get-third side) (get-third (rest side)) center)) edges))
        (set sides (rest sides)))
      (set triangles (rest triangles)))
    edges))

(document 'voronoi "Geometry" "voronoi(points)" "The borders between the Voronoi cells, where the two nearest points are equally far: segments, and rays for the borders that never end. Points on one line give lines."
  '(("points" "a list of at least 2 points with number coordinates"))
  "voronoi([[0, 0], [4, 0], [1, 2], [4, 4]])")

(define math:voronoi
  (function (points)
    (define sites (list-point-arguments "voronoi" (list points)))
    (define grid (place-points-on-grid "voronoi" sites triangle-point-limit))
    (define placed (get-grid-points grid))
    (if (< (count-items placed) 2) (fail "voronoi needs at least 2 different points"))
    (define example (find-approximate-coordinate sites))
    (define triangles (triangulate-grid-points placed))
    (if (= triangles nothing) (return (build-list (list-strip-borders example placed))))
    (define edges
      (sort-by-key
        (list-edges-with-centers (+ (count-items placed) 1) grid example triangles)))
    (define borders '())
    (while (not (is-empty edges))
      (define edge (first edges))
      (define center (get-third (rest edge)))
      (set edges (rest edges))
      (if (and (not (is-empty edges)) (= (first (first edges)) (first edge)))
          (do
            (define other (get-third (rest (first edges))))
            (set edges (rest edges))
            ; Triangles on one circle share their center, so there is no border between them.
            (if (not (= center other))
                (set borders (prepend (list 'segment center other) borders))))
          (do
            ; Counterclockwise, the outside of the hull is on the right of the edge from p to q.
            (define p (get-second edge))
            (define q (get-third edge))
            (define scale (first grid))
            (define outward
              (build-point-like example
                (+ (remove-approximate-mark (get-x center))
                   (/ (- (get-third q) (get-third p)) scale))
                (+ (remove-approximate-mark (get-y center))
                   (/ (- (get-second p) (get-second q)) scale))))
            (set borders (prepend (list 'ray center outward) borders)))))
    (build-list (reverse-items borders))))
