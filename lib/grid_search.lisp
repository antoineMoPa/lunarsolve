; Path search on a map of cells, shown step by step by the page (webui/src/search).
;
;   explore(["S..#....", "...#..G.", "........"], "a*", "dijkstra")
;
; grid_map (grid_maps.lisp) makes a map from shapes. A map can also be a list of texts, where
; S is the start, G the goal, # a wall, . a free cell, and 2 to 9 a slow cell that costs that
; much to enter. Moves go up, down, left and right.
;
; A search keeps one packed float per cell: its distance, its parent, and its priority while it
; waits. Each round takes the cell with the lowest priority. The methods only differ in it:
;
;   breadth   the order of discovery          depth    the latest discovery
;   dijkstra  the distance from the start     greedy   a guess of the distance to the goal
;   a*        the distance plus the guess

(load "graphs.lisp")
(load "grid_maps.lisp")

(define far-away 1000000000)
(define search-methods '("breadth" "depth" "dijkstra" "greedy" "a*"))

(define read-map-cell
  (function (character)
    (if (contains-item '("." "S" "G" " " "1") character) 1
    (if (= character "#") 0
    (if (contains-item '("2" "3" "4" "5" "6" "7" "8" "9") character) (parse-number character)
        (fail "a map has only S, G, . for free, # for a wall and 2 to 9 for slow cells, got" (join-texts "\"" character "\"")))))))

; (width height costs start goal), with the cells numbered row by row from 0.
(define read-search-map
  (function (name value)
    (if (is-call-to 'grid_map value) (return (take-items 5 (rest value))))
    (define rows (if (is-math-list value) (rest value) '()))
    (if (or (is-empty rows) (has-item (function (row) (not (is-text row))) rows))
        (fail name "needs a map, like grid_map(8, 5, [1, 3], [8, 3], wall([4, 2], [4, 5]))"))
    (define width (count-items (first rows)))
    (define costs '())
    (define start nothing)
    (define goal nothing)
    (define index 0)
    (if (> (* width (count-items rows)) maximum-map-cells) (fail name "draws up to 2500 cells"))
    (map-items
      (function (row)
        (if (not (= (count-items row) width)) (fail "the rows of a map have the same length"))
        (define column 0)
        (while (< column width)
          (define character (get-character row column))
          (set costs (prepend (read-map-cell character) costs))
          (if (= character "S") (if (= start nothing) (set start index) (fail "a map has only one S")))
          (if (= character "G") (if (= goal nothing) (set goal index) (fail "a map has only one G")))
          (set index (+ index 1))
          (set column (+ column 1))))
      rows)
    (if (or (= start nothing) (= goal nothing)) (fail "a map needs a start S and a goal G"))
    (list width (count-items rows) (reverse-items costs) start goal)))

; Returns (order distances path): the explored cells in order, how far each one is along the
; way it was found, and the cells of the path, or an empty path when a wall blocks the goal.
(define search-map
  (function (map-data method)
    (define width (first map-data))
    (define count (* width (get-second map-data)))
    (define costs (floats (get-third map-data)))
    (define start (get-item-at map-data 3))
    (define goal (get-item-at map-data 4))
    (define goal-column (math:mod goal width))
    (define goal-row (/ (- goal goal-column) width))
    (define guesses
      (floats-map (list '+ (list 'abs (list '+ 'row (- goal-row))) (list 'abs (list '+ 'column (- goal-column)))) '(row column)
        (floats (map-items (function (row) (build-repeated-floats row width)) (count-to (get-second map-data))))
        (floats (map-items (function (row) (floats-range 0 1 width)) (count-to (get-second map-data))))))
    (define distances (replace-float-at (build-repeated-floats far-away count) start 0))
    (define parents (build-repeated-floats -1 count))
    (define priorities (replace-float-at (build-repeated-floats far-away count) start 0))
    (define done (build-zero-floats count))
    (define improves (contains-item '("dijkstra" "a*") method))
    (define found-count 0)
    (define order '())
    (define steps '())
    (define is-searching true)
    (while is-searching
      (define cell (floats-min-position priorities))
      (if (= (floats-get priorities cell) far-away) (set is-searching false)
        (do
          (define distance (floats-get distances cell))
          (set priorities (replace-float-at priorities cell far-away))
          (set done (replace-float-at done cell 1))
          (set order (prepend cell order))
          (set steps (prepend distance steps))
          (if (= cell goal) (set is-searching false)
            (map-items
              (function (next)
                (define cost (floats-get costs next))
                (if (and (> cost 0) (= (floats-get done next) 0))
                  (do
                    (define reached (+ distance cost))
                    (define is-new (= (floats-get distances next) far-away))
                    (if (or is-new (= method "depth") (and improves (< reached (floats-get distances next))))
                      (do
                        (set found-count (+ found-count 1))
                        (set distances (replace-float-at distances next reached))
                        (set parents (replace-float-at parents next cell))
                        (define guess (floats-get guesses next))
                        (set priorities
                          (replace-float-at priorities next
                            (if (= method "breadth") found-count
                            (if (= method "depth") (- found-count)
                            (if (= method "greedy") guess
                            (if (= method "dijkstra") reached
                                ; Among equal sums, the cell nearest to the goal goes first.
                                (+ reached guess (/ guess 100000)))))))))))))
              (list-next-cells cell width count))))))
    (define path '())
    (if (= (floats-get done goal) 1)
        (do
          (define cell goal)
          (while (>= cell 0)
            (set path (prepend cell path))
            (set cell (floats-get parents cell)))))
    (list (reverse-items order) (reverse-items steps) path)))

(define list-next-cells
  (function (cell width count)
    (define column (math:mod cell width))
    (join-lists (if (< (+ column 1) width) (list (+ cell 1)) '())
      (join-lists (if (< (+ cell width) count) (list (+ cell width)) '())
        (join-lists (if (> column 0) (list (- cell 1)) '())
          (if (>= (- cell width) 0) (list (- cell width)) '()))))))

(document 'explore "Graphs" "explore(map, methods...)" "Searches a way from S to G, step by step, with each method side by side. Colors show the distance. In the page, drag S, G and the corners."
  '(("map" "grid_map(...), or a list of texts: S, G, . for free, # for a wall, 2 to 9 for slow cells")
    ("methods..." "\"a*\", \"dijkstra\", \"greedy\", \"breadth\" or \"depth\". Optional: a* and dijkstra"))
  "explore(grid_map(12, 7, [1, 4], [12, 4], wall([5, 2], [5, 7]), slow(circle([8, 3], 2), 5)))")

(define math:explore
  (function (arguments)
    (if (is-empty arguments) (fail "explore needs a map, like grid_map(8, 5, [1, 3], [8, 3], wall([4, 2], [4, 5]))"))
    (define map-data (read-search-map "explore" (first arguments)))
    (define methods (if (is-empty (rest arguments)) '("a*" "dijkstra") (rest arguments)))
    (map-items
      (function (method)
        (if (not (contains-item search-methods method))
            (fail "explore knows \"a*\", \"dijkstra\", \"greedy\", \"breadth\" and \"depth\", got" (format-math method))))
      methods)
    (define runs
      (map-items
        (function (method)
          (define found (search-map map-data method))
          (define path (get-third found))
          (list 'json-object "name" method "order" (first found) "distances" (get-second found) "path" path
            "cost" (if (is-empty path) nothing (get-last-item (get-second found)))))
        methods))
    (define describe-run
      (function (run)
        (join-texts (read-field run "name") " explored " (format-value (count-items (read-field run "order"))) " cells, "
          (if (is-empty (read-field run "path")) "no path" (join-texts "path of cost " (format-value (read-field run "cost")))))))
    (list 'picture
      (list 'json-object "kind" "search" "text" (join-with "; " (map-items describe-run runs))
        "width" (first map-data) "height" (get-second map-data) "rows" (list-map-rows map-data)
        "outlines" (if (is-call-to 'grid_map (first arguments)) (get-item-at (first arguments) 6) '()) "runs" runs))))

(document 'map_path "Graphs" "map_path(map, method)" "The points [x, y] of a way from the start to the goal, or [] when walls block it. On a map of texts they are [row, column]."
  '(("map" "as in explore")
    ("method" "as in explore. Optional: \"a*\", which gives a shortest way"))
  "map_path(grid_map(4, 3, [1, 1], [4, 1], wall([2, 1], [2, 2])))")

(define math:map_path
  (function (value method)
    (if (not (contains-item search-methods method)) (fail "map_path does not know the method" (format-math method)))
    (define map-data (read-search-map "map_path" value))
    (define width (first map-data))
    (build-matrix
      (map-items
        (function (cell)
          (define column (math:mod cell width))
          (define row (/ (- cell column) width))
          (if (is-call-to 'grid_map value) (list (+ column 1) (- (get-second map-data) row))
              (list (+ row 1) (+ column 1))))
        (get-third (search-map map-data method))))))

(document 'random_map "Graphs" "random_map(width, height, walls)" "A map for explore, from corner to corner, different on each call. Walls can close the way."
  '(("width" "how many columns")
    ("height" "how many rows")
    ("walls" "the part of cells that are walls, like 1/4"))
  "explore(random_map(20, 10, 1/4))")

(define math:random_map
  (function (width height walls)
    (expect-whole-number-between "the width" width 2 100)
    (expect-whole-number-between "the height" height 2 100)
    (if (> (* width height) maximum-map-cells) (fail "random_map makes up to 2500 cells"))
    (if (not (and (is-number walls) (>= walls 0) (<= walls 1))) (fail "walls is a part from 0 to 1, like 1/4"))
    (define chances (get-list-items (floats-to-list (random-floats (* width height) nothing))))
    (define rows '())
    (define row 0)
    (while (< row height)
      (define text "")
      (define column 0)
      (while (< column width)
        (set text
          (join-texts text
            (if (= (+ row column) 0) "S" (if (= (+ row column) (+ width height -2)) "G" (if (< (first chances) walls) "#" ".")))))
        (set chances (rest chances))
        (set column (+ column 1)))
      (set rows (prepend text rows))
      (set row (+ row 1)))
    (build-list (reverse-items rows))))

; ---- The same on graphs ----

(document 'distances "Graphs" "distances(g, vertex)" "How far every vertex is, as [vertex, distance], the nearest first. Vertices that no path reaches are left out."
  '(("g" "a graph. Without weights, each edge counts 1")
    ("vertex" "where to start"))
  "distances(graph([[1, 2, 7], [1, 3, 2], [3, 2, 3]]), 1)")

(define math:distances
  (function (network vertex)
    (expect-graph-vertex "distances" (expect-graph "distances" network) vertex)
    (define reached
      (keep-items (function (row) (not (= (get-second row) '∞)))
        (map-items (function (other) (list other (math:path_length network vertex other))) (list-graph-vertices network))))
    (build-matrix (sort-items (function (left right) (is-lighter "distances" (get-second left) (get-second right))) reached))))

(document 'visit_order "Graphs" "visit_order(g, vertex, method)" "The order in which a search visits the vertices: \"breadth\" goes level by level, \"depth\" follows one way to its end first."
  '(("g" "a graph")
    ("vertex" "where to start")
    ("method" "\"breadth\" or \"depth\". Optional: \"breadth\""))
  "visit_order(petersen_graph(), 1, \"depth\")")

(define math:visit_order
  (function (network vertex method)
    (expect-graph-vertex "visit_order" (expect-graph "visit_order" network) vertex)
    (if (not (contains-item '("breadth" "depth") method)) (fail "visit_order knows \"breadth\" and \"depth\", got" (format-math method)))
    (define waiting (list vertex))
    (define visited '())
    (while (not (is-empty waiting))
      (define current (first waiting))
      (set waiting (rest waiting))
      (if (not (contains-item visited current))
          (do
            (set visited (prepend current visited))
            (define near (rest (math:neighbors network current)))
            (set waiting (if (= method "breadth") (join-lists waiting near) (join-lists near waiting))))))
    (build-list (reverse-items visited))))
