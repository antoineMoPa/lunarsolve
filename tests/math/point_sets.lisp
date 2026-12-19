; point_sets: convex_hull, inside, delaunay and voronoi. Besides examples, the last groups check
; what defines each result, on points with many ties.
(group "finds convex hulls")
(lisp-here "(run-program \"convex_hull([[0, 3], [4, 3], [2, 1], [4, 0], [0, 0]])\")"
  "(polygon ([] 0 0) ([] 4 0) ([] 4 3) ([] 0 3))")
(math "convex_hull([0, 0], [4, 0], [0, 4]) == convex_hull([[0, 4], [0, 0], [4, 0]])" "true")
; Neither the middle of an edge nor a repeated point is a corner.
(math "convex_hull([0, 0], [1, 0], [2, 0], [2, 1], [2, 2], [1, 1], [0, 2], [0, 1], [0, 0]) == polygon([0, 0], [2, 0], [2, 2], [0, 2])" "true")
(math "convex_hull([2, 2], [0, 0], [1, 1], [1/2, 1/2]) == segment([0, 0], [2, 2])" "true")
(math "convex_hull([1, 5], [1, 2], [1, 3]) == segment([1, 2], [1, 5])" "true")
(math "convex_hull([0, 0], [1/3, 1/1000000], [1, 0]) == polygon([0, 0], [1, 0], [1/3, 1/1000000])" "true")

(group "tells if a point is inside")
(math "p = polygon([0, 0], [4, 0], [4, 4], [2, 1], [0, 4])")
(math "inside([2, 1/2], p)" "true")
(math "inside([2, 2], p)" "false")
(math "inside([1/2, 3], p)" "true")
(math "inside([5, 1], p)" "false")
(math "inside([-1, 4], p)" "false")
(math "inside([-1, 0], p)" "false")
(math "[inside([2, 1], p), inside([2, 0], p), inside([0, 4], p), inside([3, 5/2], p), inside([0, 2], p)]"
  "[true, true, true, true, true]")
; A ray from [-1, 1] passes through the corner [2, 1].
(math "[inside([-1, 1], p), inside([1, 1], p), inside([3, 1], p)]" "[false, true, true]")
(math "inside([1, 1], polygon([0, 4], [2, 1], [4, 4], [4, 0], [0, 0]))" "true")
(math "c = circle([1, 0], sqrt(2))")
(math "[inside([2, 1], c), inside([1, 0], c), inside([2, 1001/1000], c)]" "[true, true, false]")

(group "builds Delaunay triangles")
(lisp-here "(run-program \"delaunay([[0, 0], [4, 0], [1, 2], [4, 4]])\")"
  "([] (polygon ([] 0 0) ([] 4 0) ([] 1 2)) (polygon ([] 1 2) ([] 4 0) ([] 4 4)))")
(lisp-here "(run-program \"delaunay([[1, 1], [0, 0], [1, 0], [0, 1], [0, 0]])\")"
  "([] (polygon ([] 0 0) ([] 1 0) ([] 0 1)) (polygon ([] 0 1) ([] 1 0) ([] 1 1)))")
(math "delaunay([[0, 0], [4, 0], [1, 2], [4, 4]]) == delaunay([[4, 4], [1, 2], [0, 0], [4, 0]])" "true")

(group "builds Voronoi edges")
(math "voronoi([[0, 0], [1, 3]]) == [perpendicular_bisector([0, 0], [1, 3])]" "true")
(lisp-here "(run-program \"voronoi([[4, 2], [0, 0], [2, 1], [0, 0]])\")" "([] (line 4 2 -5) (line 4 2 -15))")
(math "voronoi([[0, 0], [4, 0], [0, 2]]) == [ray([2, 1], [0, 1]), ray([2, 1], [2, -3]), ray([2, 1], [4, 5])]" "true")
; The center of a square has 4 rays, and no edge of length 0.
(lisp-here "(run-program \"voronoi([[0, 0], [2, 0], [2, 2], [0, 2]])\")"
  "([] (ray ([] 1 1) ([] -1 1)) (ray ([] 1 1) ([] 1 -1)) (ray ([] 1 1) ([] 1 3)) (ray ([] 1 1) ([] 3 1)))")

(group "takes approximate numbers")
(math "inside([1, 1], approx(circle([0, 0], sqrt(2))))" "true")
(lisp-here "(run-program \"delaunay(approx([[0, 0], [sqrt(2), 0], [0, pi]]))\")"
  "([] (polygon ([] 0 0) ([] 1.414213562 0) ([] 0 3.141592654)))")
(lisp-here "(run-program \"voronoi(approx([[0, 0], [1, sqrt(2)]]))\")" "([] (line 2 2.828427124 -2.999999999))")
; The turn is 1/10^18, which approximate arithmetic rounds to 0: these are not on one line.
(lisp-here "(count-items (rest (run-program \"delaunay([[0, 0], approx([1000000001/10^9, 1]), approx([1, 999999999/10^9])])\")))" "1")

(group "explains bad arguments")
(math "unknown u")
(math "convex_hull([u, 0], [1, 1])"
  "convex_hull needs numbers, got u. Give unknowns a value, and turn roots and pi into decimals with approx(...)")
(math-contains "delaunay([[sqrt(2), 0], [1, 1], [0, 3]])" "delaunay needs numbers, got sqrt(2)")
(math-contains "voronoi([[pi, 0], [1, 1]])" "voronoi needs numbers, got pi")
(math-contains "inside([u, 0], circle([0, 0], 2))" "inside needs numbers, got u")
(math "inside([1, 1], 5)" "inside expects a polygon or a circle, got 5")
(math "inside(3, circle([0, 0], 2))" "inside expects a point like [1, 2], got 3")
(math "convex_hull([1, 2], [1, 2])" "convex_hull needs at least 2 different points")
(math-contains "convex_hull([])" "convex_hull needs points")
(math "delaunay([[1, 2], [3, 4], [1, 2]])" "delaunay needs at least 3 different points")
(math "delaunay([[1, 2], [3, 4], [5, 6]])"
  "delaunay needs points that are not all on one line, these make no triangle")
(math "voronoi([1, 2])" "voronoi needs at least 2 different points")
(math "delaunay(5)" "delaunay expects a point like [1, 2], got 5")

; ---- Properties ----
; These helpers use the distances and areas of the other geometry files, not those under test.
(group "keeps the properties of Delaunay and Voronoi")
(lisp "(define build-place (function (x y) (list '[] x y)))")
(lisp "(define build-grid (function (width height) (define points '()) (define x 0) (while (< x width) (define y 0) (while (< y height) (set points (prepend (build-place x y) points)) (set y (+ y 1))) (set x (+ x 1))) (build-list points)))")
(lisp "(define build-scattered-points (function (count divisor) (define points '()) (define seed 7) (while (< (count-items points) count) (define x (discrete-math 'mod (+ (* seed 75) 74) 65537)) (set seed (discrete-math 'mod (+ (* x 75) 74) 65537)) (set points (prepend (build-place (/ (discrete-math 'mod x 1000) divisor) (/ (discrete-math 'mod seed 1000) 100)) points))) (build-list points)))")
; The squared distance to the nearest site, and how many sites are that near.
(lisp "(define count-nearest (function (place sites) (define distances (map-items (function (site) (measure-squared-distance place site)) (rest sites))) (define nearest (fold-items (function (a b) (if (< b a) b a)) (first distances) distances)) (count-items (keep-items (function (distance) (= distance nearest)) distances))))")
(lisp "(define is-empty-circle (function (triangle sites) (define center (math:circumcenter (get-second triangle) (get-third triangle) (first (rest (rest (rest triangle)))))) (define radius (measure-squared-distance center (get-second triangle))) (not (has-item (function (site) (< (measure-squared-distance center site) radius)) (rest sites)))))")
(lisp "(define is-counterclockwise (function (triangle) (> (measure-turn (get-second triangle) (get-third triangle) (first (rest (rest (rest triangle))))) 0)))")
(lisp "(define check-delaunay (function (sites) (define triangles (rest (math:delaunay sites))) (define covered (fold-items (function (total triangle) (+ total (math:area triangle))) 0 triangles)) (list (= covered (math:area (math:convex_hull (list sites)))) (not (has-item (function (triangle) (not (and (is-counterclockwise triangle) (is-empty-circle triangle sites)))) triangles)))))")
; A corner has 3 or more nearest sites, and the middle of a border exactly 2.
(lisp "(define is-voronoi-border (function (border sites) (define p (get-second border)) (define q (get-third border)) (and (not (= p q)) (>= (count-nearest p sites) 3) (or (= (first border) 'ray) (>= (count-nearest q sites) 3)) (= (count-nearest (math:midpoint p q) sites) 2))))")
(lisp "(define check-voronoi (function (sites) (define borders (rest (math:voronoi sites))) (list (count-items borders) (not (has-item (function (border) (not (is-voronoi-border border sites))) borders)) (not (has-item (function (border) (> (count-items (keep-items (function (other) (= other border)) borders)) 1)) borders)))))")
(lisp-here "(math:delaunay (build-grid 1001 1))" "run error: delaunay takes at most 1000 points, got 1001")
(lisp "(define grid (build-grid 5 4))")
(lisp-here "(check-delaunay grid)" "(true true)")
(lisp-here "(count-items (rest (math:delaunay grid)))" "24")
; 17 inner edges between the 12 centers of the squares, and 14 rays.
(lisp-here "(check-voronoi grid)" "(31 true true)")
; 12 points on one circle, then with its center.
(lisp "(define ring (run-program \"[[5, 0], [4, 3], [3, 4], [0, 5], [-3, 4], [-4, 3], [-5, 0], [-4, -3], [-3, -4], [0, -5], [3, -4], [4, -3]]\"))")
(lisp-here "(check-delaunay ring)" "(true true)")
(lisp-here "(count-items (rest (math:delaunay ring)))" "10")
(lisp-here "(check-voronoi ring)" "(12 true true)")
(lisp "(define wheel (build-list (prepend (build-place 0 0) (rest ring))))")
(lisp-here "(check-delaunay wheel)" "(true true)")
(lisp-here "(check-voronoi wheel)" "(24 true true)")
; Every point but one on a line.
(lisp "(define comb (run-program \"[[0, 0], [1, 0], [2, 0], [3, 0], [7, 0], [2, 1/5]]\"))")
(lisp-here "(check-delaunay comb)" "(true true)")
(lisp-here "(first (rest (check-voronoi comb)))" "true")
(lisp "(define scattered (build-scattered-points 40 7))")
(lisp-here "(check-delaunay scattered)" "(true true)")
(lisp-here "(rest (check-voronoi scattered))" "(true true)")
