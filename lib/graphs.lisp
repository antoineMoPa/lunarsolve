; Graphs: vertices and edges, paths, trees, colorings.
;
; A graph is (graph ([] entry...)), as the program wrote it: ([] a b) is an edge, ([] a b w) an
; edge of weight w, and ([] a) a vertex without any edge. Vertices are numbers, texts or unknowns.
; Two edges can join the same vertices, like the bridges of Konigsberg.
; Inside this file, an edge is a plain list (a b w), and w is 1 when the program gave none.

(load "matrices.lisp")
(load "list_tools.lisp")

(define maximum-graph-vertices 200)
(define maximum-graph-edges 2000)

; ---- Reading graphs ----

(define is-vertex-name
  (function (value) (or (is-number value) (is-text value) (is-symbol value))))

(define check-graph-entry
  (function (entry)
    (if (not (and (is-math-list entry) (> (count-items entry) 1) (< (count-items entry) 5)
                  (is-vertex-name (get-second entry))
                  (or (= (count-items entry) 2) (is-vertex-name (get-third entry)))))
        (fail "graph needs edges like [1, 2], or [1, 2, 5] with the weight 5, got" (format-math entry)))
    (if (> (count-items entry) 2)
        (if (= (get-second entry) (get-third entry))
            (fail "an edge joins two different vertices, got" (format-math entry))))
    (if (= (count-items entry) 4) (expect-formula (get-item-at entry 3)))))

(define build-graph (function (entries) (list 'graph (build-matrix entries))))

(define expect-graph
  (function (name value)
    (if (not (is-call-to 'graph value))
        (fail name "expects a graph, like graph([[1, 2], [2, 3]]), got" (format-math value)))
    value))

(define list-graph-entries (function (network) (get-matrix-rows (get-second network))))

(define list-weighted-edges
  (function (network)
    (map-items
      (function (entry) (if (= (count-items entry) 2) (join-lists entry '(1)) entry))
      (keep-items (function (entry) (> (count-items entry) 1)) (list-graph-entries network)))))

; Numbers come in order. Other names keep the order of the program.
(define list-graph-vertices
  (function (network)
    (define found '())
    (map-items
      (function (entry)
        (if (not (contains-item found (first entry))) (set found (prepend (first entry) found)))
        (if (> (count-items entry) 1)
            (if (not (contains-item found (get-second entry)))
                (set found (prepend (get-second entry) found)))))
      (list-graph-entries network))
    (if (has-item (function (vertex) (not (is-number vertex))) found) (reverse-items found)
        (sort-items < found))))

(define expect-graph-vertex
  (function (name network vertex)
    (if (not (contains-item (list-graph-vertices network) vertex))
        (fail name "found no vertex" (format-math vertex) "in the graph"))
    vertex))

; The other end of edge, or nothing when vertex is not on it.
(define find-other-end
  (function (edge vertex)
    (if (= (first edge) vertex) (get-second edge)
    (if (= (get-second edge) vertex) (first edge) nothing))))

; The vertices next to vertex, once each.
(define list-adjacent-vertices
  (function (edges vertex)
    (reverse-items
      (fold-items
        (function (found edge)
          (define other (find-other-end edge vertex))
          (if (or (= other nothing) (contains-item found other)) found (prepend other found)))
        '() edges))))

; The place of vertex in vertices, from 0.
(define find-vertex-position
  (function (vertices vertex)
    (define position 0)
    (while (not (= (first vertices) vertex))
      (set vertices (rest vertices))
      (set position (+ position 1)))
    position))

; Names the vertices 0, 1, 2... Returns one list of neighbor positions for each vertex.
(define list-neighbor-positions
  (function (network)
    (define vertices (list-graph-vertices network))
    (define edges (list-weighted-edges network))
    (map-items
      (function (vertex)
        (sort-items <
          (map-items (function (other) (find-vertex-position vertices other))
                     (list-adjacent-vertices edges vertex))))
      vertices)))

; ---- Building graphs ----

(document 'graph "Graphs" "graph(edges)" "A graph from its edges. [a, b, w] gives an edge the weight w, and [a] adds a vertex alone. A graph alone in a cell draws itself."
  '(("edges" "a list like [[1, 2], [2, 3]]. Vertices are numbers or texts"))
  "graph([[1, 2], [2, 3], [3, 1], [3, 4]])")

(define math:graph
  (function (edges)
    (if (not (and (is-math-list edges) (> (count-items edges) 1)))
        (fail "graph needs a list of edges, like graph([[1, 2], [2, 3]]), got" (format-math edges)))
    (if (> (count-items (rest edges)) maximum-graph-edges)
        (fail "graph takes up to" maximum-graph-edges "edges"))
    (map-items check-graph-entry (rest edges))
    (define network (list 'graph edges))
    (if (> (count-items (list-graph-vertices network)) maximum-graph-vertices)
        (fail "graph takes up to" maximum-graph-vertices "vertices"))
    network))

(define check-vertex-count
  (function (name count smallest largest)
    (if (not (and (is-integer count) (>= count smallest) (<= count largest)))
        (fail name "needs a number of vertices from" smallest "to" (join-texts (format-value largest) ", got") (format-math count)))))

(document 'complete_graph "Graphs" "complete_graph(n)" "n vertices, and an edge between any two of them."
  '(("n" "how many vertices, from 1 to 40"))
  "complete_graph(5)")

(define math:complete_graph
  (function (count)
    (check-vertex-count "complete_graph" count 1 40)
    (if (= count 1) (return (build-graph '((1)))))
    (define edges '())
    (define left (- count 1))
    (while (> left 0)
      (define right count)
      (while (> right left)
        (set edges (prepend (list left right) edges))
        (set right (- right 1)))
      (set left (- left 1)))
    (build-graph edges)))

; The edges first -- first + 1 -- ... -- last -- first.
(define list-cycle-edges
  (function (start count)
    (map-items
      (function (step) (list (+ start step) (+ start (discrete-math 'mod (+ step 1) count))))
      (count-to count))))

(document 'cycle_graph "Graphs" "cycle_graph(n)" "n vertices in a ring."
  '(("n" "how many vertices, from 3 to 200"))
  "cycle_graph(6)")

(define math:cycle_graph
  (function (count)
    (check-vertex-count "cycle_graph" count 3 maximum-graph-vertices)
    (build-graph (list-cycle-edges 1 count))))

(document 'petersen_graph "Graphs" "petersen_graph()" "The Petersen graph: a ring of 5, a star of 5, and 5 spokes. Many guesses about graphs fail on it."
  '()
  "petersen_graph()")

(define petersen-graph
  (build-graph
    (join-lists (list-cycle-edges 1 5)
      '((1 6) (2 7) (3 8) (4 9) (5 10) (6 8) (8 10) (10 7) (7 9) (9 6)))))

(define math:petersen_graph (function () petersen-graph))

; ---- Vertices and edges ----

(document 'vertices "Graphs" "vertices(g)" "The vertices of the graph. degrees, coloring and adjacency_matrix follow this order."
  '(("g" "a graph"))
  "vertices(graph([[1, 2], [2, 3]]))")

(define math:vertices
  (function (network) (build-list (list-graph-vertices (expect-graph "vertices" network)))))

(document 'edges "Graphs" "edges(g)" "The edges of the graph, with their weights when they have one."
  '(("g" "a graph"))
  "edges(cycle_graph(4))")

(define math:edges
  (function (network)
    (build-matrix
      (keep-items (function (entry) (> (count-items entry) 1))
                  (list-graph-entries (expect-graph "edges" network))))))

(document 'neighbors "Graphs" "neighbors(g, vertex)" "The vertices that share an edge with vertex."
  '(("g" "a graph")
    ("vertex" "a vertex of the graph"))
  "neighbors(petersen_graph(), 1)")

(define math:neighbors
  (function (network vertex)
    (expect-graph-vertex "neighbors" (expect-graph "neighbors" network) vertex)
    (define found (list-adjacent-vertices (list-weighted-edges network) vertex))
    (build-list
      (keep-items (function (other) (contains-item found other)) (list-graph-vertices network)))))

(define count-edges-at
  (function (edges vertex)
    (count-items (keep-items (function (edge) (not (= (find-other-end edge vertex) nothing))) edges))))

(document 'degrees "Graphs" "degrees(g)" "How many edges each vertex has, in the order of vertices(g)."
  '(("g" "a graph"))
  "degrees(graph([[1, 2], [2, 3], [2, 4]]))")

(define math:degrees
  (function (network)
    (define edges (list-weighted-edges (expect-graph "degrees" network)))
    (build-list
      (map-items (function (vertex) (count-edges-at edges vertex)) (list-graph-vertices network)))))

(document 'adjacency_matrix "Graphs" "adjacency_matrix(g)" "The matrix with a 1, or the weight, where an edge joins row and column. Its power n counts the walks of n steps."
  '(("g" "a graph"))
  "adjacency_matrix(cycle_graph(4))")

(define math:adjacency_matrix
  (function (network)
    (define edges (list-weighted-edges (expect-graph "adjacency_matrix" network)))
    (define vertices (list-graph-vertices network))
    (build-matrix
      (map-items
        (function (row)
          (define near (keep-items (function (edge) (not (= (find-other-end edge row) nothing))) edges))
          (map-items
            (function (column)
              (fold-items
                (function (total edge)
                  (if (= (find-other-end edge row) column) (add total (get-third edge)) total))
                0 near))
            vertices))
        vertices))))

; ---- Pieces ----

; The vertices that you can reach from start.
(define list-reachable-vertices
  (function (edges start)
    (define found (list start))
    (define waiting (list start))
    (while (not (is-empty waiting))
      (define next (list-adjacent-vertices edges (first waiting)))
      (set waiting (rest waiting))
      (map-items
        (function (vertex)
          (if (not (contains-item found vertex))
              (do (set found (prepend vertex found)) (set waiting (prepend vertex waiting)))))
        next))
    found))

(define list-graph-pieces
  (function (network)
    (define edges (list-weighted-edges network))
    (define remaining (list-graph-vertices network))
    (define pieces '())
    (while (not (is-empty remaining))
      (define reached (list-reachable-vertices edges (first remaining)))
      (set pieces (prepend (keep-items (function (vertex) (contains-item reached vertex)) remaining) pieces))
      (set remaining (keep-items (function (vertex) (not (contains-item reached vertex))) remaining)))
    (reverse-items pieces)))

(document 'components "Graphs" "components(g)" "The connected pieces of the graph, each as a list of vertices."
  '(("g" "a graph"))
  "components(graph([[1, 2], [2, 3], [4, 5]]))")

(define math:components
  (function (network) (build-matrix (list-graph-pieces (expect-graph "components" network)))))

; ---- Shortest paths ----

; Plain numbers compare at once. Weights like sqrt(2) take the longer way.
(define is-lighter
  (function (name left right)
    (if (are-numbers left right) (< left right) (is-item-before name left right))))

; Dijkstra. A trail is (length path), and the path starts with its last vertex.
; Returns the best trail from start to goal, or nothing.
(define find-shortest-trail
  (function (name network start goal)
    (expect-graph name network)
    (expect-graph-vertex name network start)
    (expect-graph-vertex name network goal)
    (define edges (list-weighted-edges network))
    (map-items
      (function (edge)
        (if (is-lighter name (get-third edge) 0)
            (fail name "needs weights of 0 or more, got" (format-math (get-third edge)))))
      edges)
    (define trails (list (list 0 (list start))))
    (define done '())
    (while (not (is-empty trails))
      (define trail (first trails))
      (set trails (rest trails))
      (define vertex (first (get-second trail)))
      (if (= vertex goal) (return trail))
      (if (not (contains-item done vertex))
          (do
            (set done (prepend vertex done))
            (map-items
              (function (edge)
                (define other (find-other-end edge vertex))
                (if (not (or (= other nothing) (contains-item done other)))
                    (set trails
                      (insert-trail name
                        (list (add (first trail) (get-third edge)) (prepend other (get-second trail)))
                        trails))))
              edges))))
    nothing))

; The shortest trail stays first. Trails of the same length keep their order.
(define insert-trail
  (function (name trail trails)
    (define shorter '())
    (while (if (is-empty trails) false
               (not (is-lighter name (first trail) (first (first trails)))))
      (set shorter (prepend (first trails) shorter))
      (set trails (rest trails)))
    (join-lists (reverse-items shorter) (prepend trail trails))))

(document 'shortest_path "Graphs" "shortest_path(g, a, b)" "The vertices of a shortest path from a to b, or [] when no path joins them."
  '(("g" "a graph. Without weights, each edge counts 1")
    ("a" "the first vertex")
    ("b" "the last vertex"))
  "shortest_path(graph([[1, 2, 7], [1, 3, 2], [3, 2, 3]]), 1, 2)")

(define math:shortest_path
  (function (network start goal)
    (define trail (find-shortest-trail "shortest_path" network start goal))
    (build-list (if (= trail nothing) '() (reverse-items (get-second trail))))))

(document 'path_length "Graphs" "path_length(g, a, b)" "The length of a shortest path from a to b: the sum of its weights. It is infinity when no path joins them."
  '(("g" "a graph. Without weights, each edge counts 1")
    ("a" "the first vertex")
    ("b" "the last vertex"))
  "path_length(graph([[1, 2, 7], [1, 3, 2], [3, 2, 3]]), 1, 2)")

(define math:path_length
  (function (network start goal)
    (define trail (find-shortest-trail "path_length" network start goal))
    (if (= trail nothing) '∞ (first trail))))

; ---- Trees ----

; Kruskal: takes the lightest edges first, and skips those inside one piece.
(document 'spanning_tree "Graphs" "spanning_tree(g)" "The lightest edges that keep the graph connected, as a graph. A graph in several pieces gives one tree for each."
  '(("g" "a graph. Without weights, each edge counts 1"))
  "edges(spanning_tree(graph([[1, 2, 7], [1, 3, 2], [3, 2, 3]])))")

(define math:spanning_tree
  (function (network)
    (define entries (list-graph-entries (expect-graph "spanning_tree" network)))
    (define get-weight (function (entry) (if (= (count-items entry) 3) (get-third entry) 1)))
    (define sorted
      (sort-items
        (function (left right) (is-lighter "spanning_tree" (get-weight left) (get-weight right)))
        (keep-items (function (entry) (> (count-items entry) 1)) entries)))
    (define pieces (map-items list (list-graph-vertices network)))
    (define kept '())
    (while (not (is-empty sorted))
      (define edge (first sorted))
      (set sorted (rest sorted))
      (define joined
        (keep-items
          (function (piece) (or (contains-item piece (first edge)) (contains-item piece (get-second edge))))
          pieces))
      (if (= (count-items joined) 2)
          (do
            (set kept (prepend edge kept))
            (set pieces
              (prepend (join-lists (first joined) (get-second joined))
                (keep-items (function (piece) (not (contains-item joined piece))) pieces))))))
    (define alone (keep-items (function (entry) (= (count-items entry) 1)) entries))
    (build-graph (join-lists (reverse-items kept) alone))))

; ---- Euler paths ----

(document 'euler_path "Graphs" "euler_path(g)" "A walk that uses each edge exactly once, or [] when there is none. It comes back to its start when every degree is even."
  '(("g" "a graph"))
  "euler_path(complete_graph(5))")

; Hierholzer: walks until it is stuck, then goes back and adds the loops that it missed.
(define math:euler_path
  (function (network)
    (define edges (list-weighted-edges (expect-graph "euler_path" network)))
    (if (is-empty edges) (return (build-list '())))
    (define odd
      (keep-items (function (vertex) (= (mod-two (count-edges-at edges vertex)) 1))
                  (list-graph-vertices network)))
    (if (> (count-items odd) 2) (return (build-list '())))
    (define size (count-items edges))
    (define trail (list (if (is-empty odd) (first (first edges)) (first odd))))
    (define walk '())
    (while (not (is-empty trail))
      (define vertex (first trail))
      (define next (keep-items (function (edge) (not (= (find-other-end edge vertex) nothing))) edges))
      (if (is-empty next)
          (do (set walk (prepend vertex walk)) (set trail (rest trail)))
          (do (set trail (prepend (find-other-end (first next) vertex) trail))
              (set edges (without-first-item edges (first next))))))
    ; Edges in another piece stay out of reach.
    (build-list (if (= (count-items walk) (+ size 1)) walk '()))))

; ---- Colorings ----

(define maximum-coloring-steps 200000)

; Looks for a coloring with count colors, vertex by vertex, and goes back when it is stuck.
; order lists (position neighbors), the vertices with most neighbors first.
; Returns ((position color)...), or nothing. A new color is always the next unused one.
(define find-coloring
  (function (order count)
    (define steps 0)
    (define color-rest
      (function (waiting colored used)
        (if (is-empty waiting) (return colored))
        (set steps (+ steps 1))
        (if (> steps maximum-coloring-steps)
            (fail "coloring takes too long on this graph, try fewer vertices"))
        (define near (get-second (first waiting)))
        (define taken
          (map-items get-second
            (keep-items (function (pair) (contains-item near (first pair))) colored)))
        (define color 1)
        (while (<= color (if (< used count) (+ used 1) count))
          (if (not (contains-item taken color))
              (do
                (define found
                  (color-rest (rest waiting) (prepend (list (first (first waiting)) color) colored)
                              (if (> color used) color used)))
                (if (not (= found nothing)) (return found))))
          (set color (+ color 1)))
        nothing))
    (color-rest order '() 0)))

(define number-items
  (function (items) (combine-items list (count-to (count-items items)) items)))

(define find-smallest-coloring
  (function (network)
    (define order
      (sort-items
        (function (left right) (> (count-items (get-second left)) (count-items (get-second right))))
        (number-items (list-neighbor-positions network))))
    (define count 1)
    (define found (find-coloring order count))
    (while (= found nothing)
      (set count (+ count 1))
      (set found (find-coloring order count)))
    (number-by-first-use
      (map-items get-second
        (sort-items (function (left right) (< (first left) (first right))) found)))))

; (3 1 3 2) -> (1 2 1 3)
(define number-by-first-use
  (function (colors)
    (define seen '())
    (map-items
      (function (color)
        (if (not (contains-item seen color)) (set seen (join-lists seen (list color))))
        (+ 1 (find-vertex-position seen color)))
      colors)))

(document 'coloring "Graphs" "coloring(g)" "A color 1, 2, 3... for each vertex, in the order of vertices(g), so that no edge joins two equal colors. It uses the fewest colors possible: max(coloring(g)) is the chromatic number."
  '(("g" "a graph"))
  "coloring(petersen_graph())")

(define math:coloring
  (function (network) (build-list (find-smallest-coloring (expect-graph "coloring" network)))))

(document 'is_bipartite "Graphs" "is_bipartite(g)" "True when two colors are enough: each edge joins one side to the other."
  '(("g" "a graph"))
  "is_bipartite(cycle_graph(6))")

; A graph has two sides when each piece does: neighbors of one side are all on the other.
(define math:is_bipartite
  (function (network)
    (define edges (list-weighted-edges (expect-graph "is_bipartite" network)))
    (not (has-item (function (piece) (not (has-two-sides edges (first piece)))) (list-graph-pieces network)))))

(define has-two-sides
  (function (edges start)
    (define left (list start))
    (define right '())
    (define waiting (list start))
    (while (not (is-empty waiting))
      (define vertex (first waiting))
      (set waiting (rest waiting))
      (define is-left (contains-item left vertex))
      (define next (list-adjacent-vertices edges vertex))
      (while (not (is-empty next))
        (define other (first next))
        (set next (rest next))
        (if (contains-item (if is-left left right) other) (return false))
        (if (not (contains-item (if is-left right left) other))
            (do
              (if is-left (set right (prepend other right)) (set left (prepend other left)))
              (set waiting (prepend other waiting))))))
    true))

; ---- Chromatic polynomial ----
; Polynomials here are coefficients from the constant up. A vertex is (name neighbors).

(define maximum-chromatic-steps 3000)

(define add-coefficients
  (function (left right factor)
    (define result '())
    (while (not (and (is-empty left) (is-empty right)))
      (set result
        (prepend (+ (if (is-empty left) 0 (first left))
                    (* factor (if (is-empty right) 0 (first right)))) result))
      (if (not (is-empty left)) (set left (rest left)))
      (if (not (is-empty right)) (set right (rest right))))
    (reverse-items result)))

(define remove-vertex
  (function (network name)
    (map-items
      (function (vertex)
        (list (first vertex) (keep-items (function (other) (not (= other name))) (get-second vertex))))
      (keep-items (function (vertex) (not (= (first vertex) name))) network))))

(define find-vertex-neighbors
  (function (network name)
    (get-second (first (keep-items (function (vertex) (= (first vertex) name)) network)))))

; Two neighbors of vertex that no edge joins, or nothing when they are all joined.
(define find-open-pair
  (function (network vertex)
    (define near (get-second vertex))
    (while (not (is-empty near))
      (define known (find-vertex-neighbors network (first near)))
      (define open (keep-items (function (other) (not (contains-item known other))) (rest near)))
      (if (not (is-empty open)) (return (list (first near) (first open))))
      (set near (rest near)))
    nothing))

(define join-vertices
  (function (network left right)
    (map-items
      (function (vertex)
        (define other
          (if (= (first vertex) left) right (if (= (first vertex) right) left nothing)))
        (if (= other nothing) vertex (list (first vertex) (prepend other (get-second vertex)))))
      network)))

; Glues right onto left.
(define merge-vertices
  (function (network left right)
    (define missing
      (keep-items (function (other) (not (contains-item (find-vertex-neighbors network left) other)))
                  (find-vertex-neighbors network right)))
    (fold-items (function (smaller other) (join-vertices smaller left other))
                (remove-vertex network right) missing)))

; When the d neighbors of a vertex are all joined, they have d different colors, and k - d stay
; for the vertex. Otherwise two neighbors have different colors (join them) or the same (merge).
(define compute-chromatic-coefficients
  (function (network)
    (define steps 0)
    (define count-colorings
      (function (network)
        (set steps (+ steps 1))
        (if (> steps maximum-chromatic-steps)
            (fail "chromatic_polynomial takes too long on this graph, try fewer edges"))
        (if (is-empty network) (return '(1)))
        (define vertex
          (fold-items
            (function (best other)
              (if (< (count-items (get-second other)) (count-items (get-second best))) other best))
            (first network) (rest network)))
        (define pair (find-open-pair network vertex))
        (if (= pair nothing)
            (do
              (define smaller (count-colorings (remove-vertex network (first vertex))))
              (add-coefficients (prepend 0 smaller) smaller (- (count-items (get-second vertex)))))
            (add-coefficients
              (count-colorings (join-vertices network (first pair) (get-second pair)))
              (count-colorings (merge-vertices network (first pair) (get-second pair)))
              1))))
    (count-colorings network)))

(define build-polynomial-value
  (function (coefficients x)
    (define power -1)
    (fold-items
      (function (total coefficient)
        (set power (+ power 1))
        (if (= coefficient 0) total (add total (multiply coefficient (raise x power)))))
      0 coefficients)))

(document 'chromatic_polynomial "Graphs" "chromatic_polynomial(g, k)" "How many ways there are to color the vertices with k colors, without an edge between equal colors."
  '(("g" "a graph")
    ("k" "a number of colors, or an unknown for the polynomial"))
  "unknown k; chromatic_polynomial(cycle_graph(5), k)")

(define math:chromatic_polynomial
  (function (network k)
    (expect-graph "chromatic_polynomial" network)
    (expect-formula k)
    (build-polynomial-value
      (compute-chromatic-coefficients (number-items (list-neighbor-positions network))) k)))
