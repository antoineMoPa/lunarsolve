; Draws graphs, with the geometry view.
;
; The vertices stand on a circle, in the order of vertices(g), and the first one is at the top.

(load "graphs.lisp")
(load "geometry_pictures.lisp")

(define drawn-graph-digits 12)

; The point at turn (1 is the whole circle) clockwise from the top, as decimals.
(define find-circle-point
  (function (turn radius)
    (define angle (multiply (* 2 turn) 'π))
    (define read-decimal
      (function (name)
        (approximate-formula (multiply radius (build-function-call name (list angle))) drawn-graph-digits)))
    (build-point (read-decimal 'sin) (read-decimal 'cos))))

(define list-circle-points
  (function (count radius)
    (map-items (function (index) (find-circle-point (/ index count) radius)) (count-to count))))

; The Petersen graph has its own well known picture: a star inside a ring.
(define list-vertex-points
  (function (network)
    (if (= network petersen-graph) (join-lists (list-circle-points 5 2) (list-circle-points 5 1))
        (list-circle-points (count-items (list-graph-vertices network)) 1))))

(define build-edge-segments
  (function (edges vertices points)
    (define find-point
      (function (vertex) (get-item-at points (find-vertex-position vertices vertex))))
    (define drawn '())
    (build-list
      (fold-items
        (function (segments edge)
          (define count-like-it
            (function (others) (count-items (keep-items (function (other) (has-same-ends other edge)) others))))
          (define position (- (count-like-it drawn) (/ (- (count-like-it edges) 1) 2)))
          (set drawn (prepend edge drawn))
          (join-lists segments
            (build-bent-edge (find-point (first edge)) (find-point (get-second edge)) position)))
        '() edges))))

(define edge-bend 1/6)

; Several edges between the same two vertices bend away from each other, so that all of them show.
; position is 0 for a straight edge.
(define build-bent-edge
  (function (start end position)
    ; Both directions of an edge bend to the same side.
    (if (< (format-value end) (format-value start))
        (do (define swapped start) (set start end) (set end swapped)))
    (if (= position 0) (return (list (list 'segment start end))))
    (define along (subtract end start))
    (define middle
      (add (divide (add start end) 2)
           (multiply (* position edge-bend)
                     (list '[] (multiply -1 (get-third along)) (get-second along)))))
    (list (list 'segment start middle) (list 'segment middle end))))

; "4 vertices, 5 edges"
(define describe-graph
  (function (network)
    (define vertex-count (count-items (list-graph-vertices network)))
    (define edge-count (count-items (list-weighted-edges network)))
    (join-texts (format-value vertex-count) (if (= vertex-count 1) " vertex, " " vertices, ")
                (format-value edge-count) (if (= edge-count 1) " edge" " edges"))))

; edge-groups holds lists of edges. Each list gets its own color.
(define build-graph-picture
  (function (network edge-groups)
    (define vertices (list-graph-vertices network))
    (define points (list-vertex-points network))
    (define drawn (keep-items (function (edges) (not (is-empty edges))) edge-groups))
    (define picture
      (build-geometry-picture
        (join-lists
          (map-items (function (edges) (build-edge-segments edges vertices points)) drawn)
          (combine-items (function (vertex point) (list 'named vertex point)) vertices points))))
    (define label-edges
      (function (edges)
        (define count (count-items edges))
        (join-texts (format-value count) (if (= count 1) " edge" " edges"))))
    (replace-picture-text (relabel-picture picture (map-items label-edges drawn) format-latex-text)
                          (join-texts "graph: " (describe-graph network)))))

; The terminal reads the text of a picture. The points of the circle say nothing useful there.
(define replace-picture-text
  (function (picture text)
    (list 'picture (replace-field (get-second picture) "text" (function (old) text)))))

; Computes the field of a json-object again from its old value.
(define replace-field
  (function (object searched compute)
    (define fields (rest object))
    (define changed '(json-object))
    (while (not (is-empty fields))
      (define name (first fields))
      (set changed
        (prepend (if (= name searched) (compute (get-second fields)) (get-second fields)) (prepend name changed)))
      (set fields (rest (rest fields))))
    (reverse-items changed)))

(define read-field
  (function (object searched)
    (define fields (rest object))
    (while (not (= (first fields) searched)) (set fields (rest (rest fields))))
    (get-second fields)))

; The first groups of the picture get these texts in the legend, instead of what draw wrote.
(define relabel-picture
  (function (picture texts write-latex)
    (list 'picture
      (replace-field (get-second picture) "items"
        (function (items)
          (map-items
            (function (item)
              (define group (read-field item "group"))
              (if (>= group (count-items texts)) item
                  (do (define text (get-item-at texts group))
                      (replace-field (replace-field item "text" (function (old) text))
                                     "latex" (function (old) (write-latex text))))))
            items))))))

(define show-graph
  (function (network) (build-graph-picture network (list (list-weighted-edges network)))))

(register-picture-maker 'graph show-graph)

; ---- highlight ----

; The edges of a walk through these vertices.
(define list-walk-edges
  (function (vertices)
    (define edges '())
    (while (> (count-items vertices) 1)
      (set edges (prepend (list (first vertices) (get-second vertices) 1) edges))
      (set vertices (rest vertices)))
    (reverse-items edges)))

(define has-same-ends
  (function (left right) (= (find-other-end left (first right)) (get-second right))))

(document 'highlight "Graphs" "highlight(g, part)" "Draws the graph, with a part of it in another color."
  '(("g" "a graph")
    ("part" "a path, like [1, 2, 3], or a graph with some of the edges, like spanning_tree(g)"))
  "g = petersen_graph(); highlight(g, spanning_tree(g))")

(define math:highlight
  (function (network part)
    (define edges (list-weighted-edges (expect-graph "highlight" network)))
    (define chosen
      (if (is-call-to 'graph part) (list-weighted-edges part) (list-walk-edges (get-list-items part))))
    (map-items
      (function (edge)
        (if (not (has-item (function (known) (has-same-ends known edge)) edges))
            (fail "highlight found no edge between" (format-math (first edge)) "and" (format-math (get-second edge)))))
      chosen)
    (define is-chosen
      (function (edge) (has-item (function (other) (has-same-ends edge other)) chosen)))
    (build-graph-picture network
      (list (keep-items (function (edge) (not (is-chosen edge))) edges) (keep-items is-chosen edges)))))
