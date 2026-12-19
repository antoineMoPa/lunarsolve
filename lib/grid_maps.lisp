; Maps for explore, from shapes: grid_map(20, 8, [2, 5], [17, 4], wall([5, 3], [5, 7]), polygon(...)).
;
; The cells are the points with whole coordinates: x from 1 to the width, to the right, and y from
; 1 to the height, up, like in draw. A shape covers the cells inside it and under its edges, so
; that no way slips through. A later shape covers an earlier one.
;
; A map is (grid_map width height costs start goal outlines): costs go row by row from the top,
; with 0 for a wall, and outlines are what the page draws over the cells.

(load "shapes.lisp")
(load "geometry_pictures.lisp")

(define maximum-map-cells 2500)

(define replace-float-at
  (function (numbers index value)
    (floats (floats-slice numbers 0 index) value (floats-slice numbers (+ index 1) (floats-count numbers)))))

(define build-repeated-floats (function (value count) (floats-range value 0 count)))

(define round-to-whole (function (value) (floor (+ value 1/2))))
(define round-up (function (value) (- (floor (- value)))))

; ---- The cells of a shape, as spans (y from to) ----

; Steps one cell at a time along the longer side. Moves go up, down, left and right, so they
; cannot cross such a line, even a slanted one.
(define list-edge-spans
  (function (from to)
    (define x (round-to-whole (first from)))
    (define y (round-to-whole (get-second from)))
    (define across (- (round-to-whole (first to)) x))
    (define up (- (round-to-whole (get-second to)) y))
    (define steps (if (> (get-size across) (get-size up)) (get-size across) (get-size up)))
    (if (= steps 0) (return (list (list y x x))))
    (if (> steps 10000) (fail "grid_map got a shape far larger than the map"))
    (map-items
      (function (step)
        (define column (+ x (round-to-whole (/ (* across step) steps))))
        (list (+ y (round-to-whole (/ (* up step) steps))) column column))
      (count-to (+ steps 1)))))

(define list-corner-pairs
  (function (corners is-closed)
    (define pairs '())
    (define previous (first corners))
    (map-items
      (function (corner) (do (set pairs (prepend (list previous corner) pairs)) (set previous corner)))
      (rest corners))
    (if is-closed (prepend (list previous (first corners)) pairs) pairs)))

; Between each two crossings of a row with the edges.
(define list-inner-spans
  (function (edges height)
    (fold-items
      (function (found index)
        (define y (+ index 1))
        (define crossings
          (sort-items <
            (map-items
              (function (edge)
                (define low (first edge))
                (define high (get-second edge))
                (+ (first low) (/ (* (- y (get-second low)) (- (first high) (first low))) (- (get-second high) (get-second low)))))
              (keep-items
                (function (edge) (not (= (<= (get-second (first edge)) y) (<= (get-second (get-second edge)) y))))
                edges))))
        (while (not (is-empty crossings))
          (set found (prepend (list y (round-up (first crossings)) (floor (get-second crossings))) found))
          (set crossings (rest (rest crossings))))
        found)
      '() (count-to height))))

(define list-circle-spans
  (function (center radius height)
    (define found (list-edge-spans center center))
    (map-items
      (function (index)
        (define rise (- (+ index 1) (get-second center)))
        (define left (- (* radius radius) (* rise rise)))
        (if (>= left 0)
            (do
              (define half (+ (approximate-formula (math:sqrt left) 12) 1/1000000000))
              (set found (prepend (list (+ index 1) (round-up (- (first center) half)) (floor (+ (first center) half))) found)))))
      (count-to height))
    found))

; ---- Shapes ----

(define find-shape-corners
  (function (shape)
    (map-items convert-point-to-decimals (if (is-point shape) (list shape) (rest shape)))))

(define list-shape-spans
  (function (shape height)
    (if (is-call-to 'circle shape)
        (list-circle-spans (convert-point-to-decimals (get-second shape)) (find-circle-size shape) height)
        (do
          (define corners (find-shape-corners shape))
          (define edges (if (is-point shape) (list (list (first corners) (first corners)))
                            (list-corner-pairs corners (is-call-to 'polygon shape))))
          (define spans
            (fold-items (function (found edge) (join-lists (list-edge-spans (first edge) (get-second edge)) found)) '() edges))
          (if (is-call-to 'polygon shape) (join-lists (list-inner-spans edges height) spans) spans)))))

(define find-circle-size (function (circle) (convert-to-decimal (build-square-root (get-third circle)))))

(define describe-outline
  (function (shape cost)
    (if (is-call-to 'circle shape)
        (list 'json-object "kind" "circle" "points" (list (convert-point-to-decimals (get-second shape)))
          "radius" (find-circle-size shape) "cost" cost)
        (list 'json-object "kind" (if (is-point shape) "point" (if (is-call-to 'polygon shape) "polygon" "segment"))
          "points" (find-shape-corners shape) "radius" 0 "cost" cost))))

; ((shape cost)...), from shapes, slow(shape, cost) and lists of them.
(define list-obstacles
  (function (value cost)
    (if (is-call-to 'slow value) (list-obstacles (get-second value) (get-third value))
    (if (or (is-point value) (and (is-shape value) (contains-item '(segment polygon circle) (first value)))) (list (list value cost))
    (if (is-math-list value)
        (fold-items (function (found item) (join-lists found (list-obstacles item cost))) '() (rest value))
        (fail "grid_map takes walls, segments, polygons, circles, points, and slow(shape, cost), got" (format-math value)))))))

(document 'wall "Graphs" "wall(points...)" "A wall for grid_map that goes from point to point."
  '(("points..." "two points or more"))
  "explore(grid_map(8, 5, [1, 3], [8, 3], wall([3, 1], [3, 4], [6, 4])))")

(define math:wall
  (function (arguments)
    (map-items (function (point) (expect-point "wall" point)) arguments)
    (if (< (count-items arguments) 2) (fail "wall needs two points or more, like wall([3, 1], [3, 4])"))
    (build-list (map-items (function (pair) (list 'segment (first pair) (get-second pair)))
                           (reverse-items (list-corner-pairs arguments false))))))

(document 'slow "Graphs" "slow(shape, cost)" "Ground for grid_map that can be crossed, but costs more per cell than 1."
  '(("shape" "a polygon, a circle, a wall or a point")
    ("cost" "a whole number from 1 to 9. 1 clears the ground again"))
  "explore(grid_map(8, 5, [1, 3], [8, 3], slow(circle([4, 3], 1), 5)))")

(define math:slow
  (function (shape cost)
    (expect-whole-number-between "the cost of slow" cost 1 9)
    (list-obstacles shape cost)
    (list 'slow shape cost)))

(document 'grid_map "Graphs" "grid_map(width, height, start, goal, obstacles...)" "A map for explore, with obstacles from points and shapes. In the page, drag the start, the goal and the corners."
  '(("width, height" "how many cells. [1, 1] is the cell at the bottom left")
    ("start, goal" "points with whole coordinates, like [2, 5]")
    ("obstacles..." "wall(p, q...), polygon(...), circle(...), a point, or slow(shape, cost). They can hang over the map. A later one covers an earlier one"))
  "explore(grid_map(12, 7, [1, 4], [12, 4], polygon([4, 2], [8, 2], [6, 7]), wall([10, 3], [10, 7])))")

(define math:grid_map
  (function (arguments)
    (if (< (count-items arguments) 4) (fail "write grid_map(width, height, start, goal, obstacles...)"))
    (define width (first arguments))
    (define height (get-second arguments))
    (expect-whole-number-between "the width" width 1 maximum-map-cells)
    (expect-whole-number-between "the height" height 1 maximum-map-cells)
    (if (> (* width height) maximum-map-cells) (fail "grid_map has up to 2500 cells"))
    (define find-cell
      (function (meaning point)
        (expect-point "grid_map" point)
        (define x (get-second point))
        (define y (get-third point))
        (if (not (and (is-integer x) (is-integer y) (>= x 1) (<= x width) (>= y 1) (<= y height)))
            (fail (join-texts "grid_map needs a " meaning " on a cell, from [1, 1] to " (format-math (list '[] width height))
                              ", got " (format-math point))))
        (+ (* (- height y) width) (- x 1))))
    (define start (find-cell "start" (get-third arguments)))
    (define goal (find-cell "goal" (get-item-at arguments 3)))
    (if (= start goal) (fail "grid_map needs a goal away from the start"))
    (define obstacles
      (fold-items (function (found value) (join-lists found (list-obstacles value 0))) '() (drop-items 4 arguments)))
    (define costs (build-repeated-floats 1 (* width height)))
    (map-items
      (function (obstacle)
        (map-items
          (function (span)
            (define from (if (< (get-second span) 1) 1 (get-second span)))
            (define to (if (> (get-third span) width) width (get-third span)))
            (if (and (>= (first span) 1) (<= (first span) height) (<= from to))
                (do
                  (define cell (+ (* (- height (first span)) width) (- from 1)))
                  (define count (+ (- to from) 1))
                  (set costs
                    (floats (floats-slice costs 0 cell) (build-repeated-floats (get-second obstacle) count)
                            (floats-slice costs (+ cell count) (* width height)))))))
          (list-shape-spans (first obstacle) height)))
      obstacles)
    ; The start and the goal stay free, also under a shape that the person drags over them.
    (set costs (replace-float-at (replace-float-at costs start 1) goal 1))
    (list 'grid_map width height (get-list-items (floats-to-list costs)) start goal
      (map-items (function (obstacle) (describe-outline (first obstacle) (get-second obstacle))) obstacles))))

(define format-grid-map
  (function (value)
    (join-texts "a map of " (format-value (get-item-at value 1)) " by " (format-value (get-item-at value 2))
                " cells. explore(map) shows it")))

(register-shown-kind 'grid_map format-grid-map (function (value) (format-latex-text (format-grid-map value))))

; The rows of the map as texts, as the page draws them.
(define list-map-rows
  (function (map-data)
    (define width (first map-data))
    (define rows '())
    (define row "")
    (define index 0)
    (map-items
      (function (cost)
        (set row
          (join-texts row
            (if (= index (get-item-at map-data 3)) "S" (if (= index (get-item-at map-data 4)) "G"
            (if (= cost 0) "#" (if (= cost 1) "." (format-value cost)))))))
        (set index (+ index 1))
        (if (= (count-items row) width) (do (set rows (prepend row rows)) (set row ""))))
      (get-third map-data))
    (reverse-items rows)))
