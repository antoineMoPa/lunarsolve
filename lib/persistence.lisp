; The loops and pieces of a point cloud, at every distance.
;
; Two points join when their distance is at most r, and three points that all join make a filled
; triangle: this is the Vietoris-Rips complex. As r grows from 0, pieces merge, and loops appear
; and fill up. Each piece or loop gives a bar, from its birth to its death.

(load "shapes.lisp")
(load "geometry_pictures.lisp")
(load "point_sets.lisp")
(load "graph_pictures.lisp")
(load "topology.lisp")

(define maximum-cloud-points 40)
(define cloud-digits 30)
(define cloud-grid 100000000000000000000)

; ---- Distances ----

; Roots and pi become decimals here, only to put the distances in order.
(define convert-cloud-number
  (function (value)
    (define number (if (is-number value) value (approximate-formula value cloud-digits)))
    (if (not (is-number number))
        (fail "persistence needs points with real numbers, got" (format-math value)))
    (remove-approximate-mark number)))

; Rounds the square of a distance, so that equal distances stay equal after decimals.
(define round-to-cloud-grid
  (function (number) (/ (floor (+ (* number cloud-grid) 1/2)) cloud-grid)))

(define read-cloud
  (function (name points)
    (define found (map-items (function (point) (expect-point name point)) (get-list-items points)))
    (if (is-empty found) (fail name "needs at least 1 point, like [[0, 0], [1, 0], [0, 1]]"))
    (if (> (count-items found) maximum-cloud-points)
        (fail name "takes up to" maximum-cloud-points (join-texts "points, got " (format-value (count-items found)))))
    found))

; Returns (square first-index second-index) for each pair of points, the closest pair first.
(define list-cloud-edges
  (function (points)
    (define numbers
      (map-items (function (point) (map-items convert-cloud-number (rest point))) points))
    (define edges '())
    (define left 0)
    (while (not (is-empty numbers))
      (define here (first numbers))
      (set numbers (rest numbers))
      (define right left)
      (map-items
        (function (there)
          (set right (+ right 1))
          (define across (- (first there) (first here)))
          (define up (- (get-second there) (get-second here)))
          (set edges
            (prepend (list (round-to-cloud-grid (+ (* across across) (* up up))) left right) edges)))
        numbers)
      (set left (+ left 1)))
    (sort-items
      (function (a b)
        (if (= (first a) (first b)) (is-simplex-before (rest a) (rest b)) (< (first a) (first b))))
      edges)))

; The exact distance between the ends of an edge, like sqrt(2). Decimal points give decimals.
(define measure-cloud-edge
  (function (points edge)
    (define start (get-item-at points (get-second edge)))
    (define end (get-item-at points (get-third edge)))
    (define across (subtract (get-x end) (get-x start)))
    (define up (subtract (get-y end) (get-y start)))
    (define square (add (multiply across across) (multiply up up)))
    (if (or (is-approximate across) (is-approximate up))
        (approximate-formula (build-power square 1/2) 10)
        (build-square-root square))))

; ---- Bars ----

; Adds the edges one by one, the shortest first. Returns (dimension birth-edge death-edge) rows,
; where nothing stands for 0 as a birth, and for infinity as a death.
;
; Edge number n is the bit 2^n, so a loop is a whole number, and xor adds loops. An edge inside
; one piece opens a loop. The border of a triangle closes the loop with the same highest bit, once
; the borders before it are taken out.
(define find-cloud-bars
  (function (count edges)
    (define pieces (map-items list (count-to count)))
    ; (point ((neighbor bit)...)) for the edges so far.
    (define links (map-items (function (index) (list index '())) (count-to count)))
    (define find-links
      (function (index) (get-second (get-item-at links index))))
    (define bars '())
    ; The edges that opened a loop, as (bit edge), the newest first.
    (define open-loops '())
    ; The borders of triangles, the highest first. No two have the same highest bit.
    (define borders '())
    (define bit 1)
    (while (not (is-empty edges))
      (define edge (first edges))
      (define left (get-second edge))
      (define right (get-third edge))
      (define joined
        (keep-items (function (piece) (or (contains-item piece left) (contains-item piece right))) pieces))
      (if (= (count-items joined) 2)
          (do
            (set bars (prepend (list 0 nothing edge) bars))
            (set pieces
              (prepend (join-lists (first joined) (get-second joined))
                (keep-items (function (piece) (not (contains-item joined piece))) pieces))))
          (do
            (set open-loops (prepend (list bit edge) open-loops))
            (define left-links (find-links left))
            (define right-links (find-links right))
            (while (and (not (is-empty left-links)) (not (is-empty open-loops)))
              (define link (first left-links))
              (set left-links (rest left-links))
              (define match
                (keep-items (function (other) (= (first other) (first link))) right-links))
              (if (not (is-empty match))
                  (do
                    (define border
                      (reduce-border (+ bit (get-second link) (get-second (first match))) borders))
                    (if (not (= border 0))
                        (do
                          (set borders (insert-border border borders))
                          ; The first bit that is not above the border is its highest one.
                          (define closed
                            (first (keep-items (function (loop) (<= (first loop) border)) open-loops)))
                          (set open-loops
                            (keep-items (function (loop) (not (= (first loop) (first closed)))) open-loops))
                          (if (< (first (get-second closed)) (first edge))
                              (set bars (prepend (list 1 (get-second closed) edge) bars))))))))))
      (define new-bit bit)
      (set links
        (map-items
          (function (entry)
            (if (= (first entry) left) (list left (prepend (list right new-bit) (get-second entry)))
            (if (= (first entry) right) (list right (prepend (list left new-bit) (get-second entry)))
                entry)))
          links))
      (set bit (* bit 2))
      (set edges (rest edges)))
    (join-lists
      (map-items (function (piece) (list 0 nothing nothing)) pieces) bars)))

; Takes the highest bit away as long as a border has the same one. Such an xor makes it smaller.
(define reduce-border
  (function (border borders)
    (while (not (is-empty borders))
      (define smaller (discrete-math 'xor border (first borders)))
      (if (< smaller border) (set border smaller))
      (set borders (rest borders)))
    border))

(define insert-border
  (function (border borders)
    (define higher '())
    (while (if (is-empty borders) false (> (first borders) border))
      (set higher (prepend (first borders) higher))
      (set borders (rest borders)))
    (join-lists (reverse-items higher) (prepend border borders))))

; Pieces come first, then loops. The longest bars of each come first.
(define list-persistence-rows
  (function (points)
    (define bars (find-cloud-bars (count-items points) (list-cloud-edges points)))
    (define measure-end
      (function (edge otherwise) (if (= edge nothing) otherwise (measure-cloud-edge points edge))))
    (define measure-bar-length
      (function (bar)
        (define read-decimal
          (function (edge)
            (if (= edge nothing) 0 (approximate-formula (build-power (first edge) 1/2) 15))))
        (- (read-decimal (get-third bar)) (read-decimal (get-second bar)))))
    (define is-bar-before
      (function (left right)
        (if (not (= (first left) (first right))) (< (first left) (first right))
        (if (= (get-third left) nothing) true
        (if (= (get-third right) nothing) false
            (> (measure-bar-length left) (measure-bar-length right)))))))
    (map-items
      (function (bar)
        (list (first bar) (measure-end (get-second bar) 0) (measure-end (get-third bar) '∞)))
      (sort-items is-bar-before bars))))

(document 'persistence "Topology" "persistence(points)" "The pieces and loops of a point cloud, as rows [dimension, birth, death]. Points join once their distance is at most r. Dimension 0 is a piece, 1 is a loop, birth and death are values of r. Long bars show the real shape, short ones are noise."
  '(("points" "a list of points [x, y], up to 40"))
  "persistence([[0, 0], [1, 0], [1, 1], [0, 1]])")

(define math:persistence
  (function (points) (build-matrix (list-persistence-rows (read-cloud "persistence" points)))))

; ---- Picture ----

(document 'persistence_plot "Topology" "persistence_plot(points)" "Draws the bars of persistence(points) from birth to death, pieces in one color and loops in another. The piece that never ends is an arrow without end."
  '(("points" "a list of points [x, y], up to 40"))
  "persistence_plot([[0, 0], [1, 0], [1, 1], [0, 1]])")

(define math:persistence_plot
  (function (points)
    (define rows (list-persistence-rows (read-cloud "persistence_plot" points)))
    (define read-decimal (function (value) (if (is-number value) value (approximate-formula value 12))))
    (define ends
      (map-items (function (row) (read-decimal (get-third row)))
                 (keep-items (function (row) (not (= (get-third row) '∞))) rows)))
    (define longest (if (is-empty ends) 1 (find-largest-number ends)))
    ; All the bars together are half as high as they are wide.
    (define step (/ longest (* 2 (count-items rows))))
    (define height 0)
    (define drawn
      (map-items
        (function (row)
          (set height (- height step))
          (define start (build-point (read-decimal (get-second row)) height))
          (list (first row)
            (if (= (get-third row) '∞) (list 'ray start (build-point longest height))
                (list 'segment start (build-point (read-decimal (get-third row)) height)))))
        rows))
    (define list-drawn-bars
      (function (dimension)
        (map-items get-second (keep-items (function (bar) (= (first bar) dimension)) drawn))))
    (define pieces (list-drawn-bars 0))
    (define loops (list-drawn-bars 1))
    (define count-loops (count-items loops))
    (replace-picture-text
      (relabel-picture
        (build-geometry-picture
          (map-items build-list (if (is-empty loops) (list pieces) (list pieces loops))))
        (list "pieces" "loops") format-latex-text)
      (join-texts "persistence: " (format-value (count-items pieces))
        (if (= (count-items pieces) 1) " piece, " " pieces, ")
        (format-value count-loops) (if (= count-loops 1) " loop" " loops")))))
