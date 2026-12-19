; Shapes built from triangles: Euler characteristic, Betti numbers and homology.
;
; A complex is (complex ([] simplex...)), and a simplex is ([] 1 2 3), with its vertices in order.
; The value keeps only the largest simplices, because each of them gives all its faces.
; Inside this file, a simplex is a plain list (1 2 3).

(load "matrices.lisp")
(load "list_tools.lisp")
(load "latex.lisp")
(load "point_sets.lisp")

(define maximum-simplex-size 9)
(define maximum-largest-simplices 400)

; ---- Simplices ----

; True when left comes first: (1 2 5) is before (1 3 4).
(define is-simplex-before
  (function (left right)
    (while (not (is-empty left))
      (if (is-empty right) (return false))
      (if (not (= (first left) (first right))) (return (< (first left) (first right))))
      (set left (rest left))
      (set right (rest right)))
    (not (is-empty right))))

; Sorts, and keeps one of each.
(define sort-simplices
  (function (simplices)
    (reverse-items
      (fold-items
        (function (kept simplex)
          (if (is-empty kept) (list simplex)
          (if (= (first kept) simplex) kept (prepend simplex kept))))
        '()
        (sort-items is-simplex-before simplices)))))

; Both are sorted.
(define is-face-of
  (function (face simplex)
    (while (and (not (is-empty face)) (<= (count-items face) (count-items simplex)))
      (if (= (first face) (first simplex)) (set face (rest face)))
      (set simplex (rest simplex)))
    (is-empty face)))

; The faces with size vertices: (1 2 3) with size 2 gives (1 2) (1 3) (2 3).
(define list-faces-of-size
  (function (simplex size)
    (if (= size 0) '(())
    (if (> size (count-items simplex)) '()
        (join-lists
          (map-items (function (face) (prepend (first simplex) face))
                     (list-faces-of-size (rest simplex) (- size 1)))
          (list-faces-of-size (rest simplex) size))))))

(define read-simplex
  (function (value)
    (if (not (and (is-math-list value) (> (count-items value) 1)
                  (not (has-item (function (vertex) (not (is-integer vertex))) (rest value)))))
        (fail "complex needs lists of whole numbers, like complex([[1, 2, 3], [2, 3, 4]]), got" (format-math value)))
    (define vertices (sort-items < (rest value)))
    (if (not (= (count-items (sort-simplices (map-items list vertices))) (count-items vertices)))
        (fail "a simplex names each vertex once, got" (format-math value)))
    (if (> (count-items vertices) maximum-simplex-size)
        (fail "complex takes simplices of up to" maximum-simplex-size "vertices"))
    vertices))

; ---- Complexes ----

; Drops the simplices that are faces of larger ones.
(define build-complex
  (function (simplices)
    (define unique (sort-simplices simplices))
    (define largest
      (keep-items
        (function (simplex)
          (not (has-item
                 (function (other)
                   (and (> (count-items other) (count-items simplex)) (is-face-of simplex other)))
                 unique)))
        unique))
    (list 'complex (build-matrix largest))))

(define expect-complex
  (function (name value)
    (if (not (is-call-to 'complex value))
        (fail name "expects a complex, like torus() or complex([[1, 2, 3], [2, 3, 4]]), got" (format-math value)))
    value))

(define list-largest-simplices
  (function (shape) (get-matrix-rows (get-second shape))))

(define find-complex-dimension
  (function (shape)
    (- (find-largest-number (map-items count-items (list-largest-simplices shape))) 1)))

(define list-simplices-of-dimension
  (function (shape dimension)
    (sort-simplices
      (fold-items
        (function (found simplex) (join-lists (list-faces-of-size simplex (+ dimension 1)) found))
        '() (list-largest-simplices shape)))))

; One list of simplices for each dimension, from the vertices up.
(define list-simplices-by-dimension
  (function (shape)
    (map-items (function (dimension) (list-simplices-of-dimension shape dimension))
               (count-to (+ (find-complex-dimension shape) 1)))))

(document 'complex "Topology" "complex(simplices)" "A shape glued from points, edges, triangles and so on. Give the largest simplices as lists of vertex numbers: their faces come with them."
  '(("simplices" "a list like [[1, 2, 3], [3, 4]]: a triangle with a tail"))
  "complex([[1, 2, 3], [2, 3, 4]])")

(define math:complex
  (function (simplices)
    (if (not (and (is-math-list simplices) (> (count-items simplices) 1)))
        (fail "complex needs a list of simplices, like complex([[1, 2, 3], [2, 3, 4]]), got" (format-math simplices)))
    (if (> (count-items (rest simplices)) maximum-largest-simplices)
        (fail "complex takes up to" maximum-largest-simplices "simplices"))
    (build-complex (map-items read-simplex (rest simplices)))))

(document 'simplices "Topology" "simplices(c, n)" "The simplices of dimension n, in order: 0 for vertices, 1 for edges, 2 for triangles."
  '(("c" "a complex")
    ("n" "the dimension"))
  "simplices(complex([[1, 2, 3], [2, 3, 4]]), 1)")

(define math:simplices
  (function (shape dimension)
    (expect-complex "simplices" shape)
    (if (not (and (is-integer dimension) (>= dimension 0)))
        (fail "simplices needs a dimension of 0 or more, got" (format-math dimension)))
    (build-matrix (list-simplices-of-dimension shape dimension))))

; ---- Ready-made shapes ----

(document 'sphere "Topology" "sphere(n)" "The sphere of dimension n: the surface of a simplex. sphere(1) is a circle, sphere(2) a hollow tetrahedron."
  '(("n" "the dimension, from 0 to 6"))
  "betti(sphere(2))")

(define math:sphere
  (function (dimension)
    (if (not (and (is-integer dimension) (>= dimension 0) (<= dimension 6)))
        (fail "sphere needs a dimension from 0 to 6, got" (format-math dimension)))
    (define vertices (map-items (function (index) (+ index 1)) (count-to (+ dimension 2))))
    (build-complex (list-faces-of-size vertices (+ dimension 1)))))

; Turns each of the first triangles by 0, 1, ... size-1 steps around the vertices 1 to size.
(define turn-triangles
  (function (triangles size)
    (fold-items
      (function (found step)
        (join-lists
          (map-items
            (function (triangle)
              (sort-items <
                (map-items (function (vertex) (+ 1 (discrete-math 'mod (+ vertex step) size))) triangle)))
            triangles)
          found))
      '() (count-to size))))

(document 'torus "Topology" "torus()" "The surface of a ring, with 7 vertices and 14 triangles: no torus has fewer."
  '()
  "homology(torus())")

(define math:torus
  (function () (build-complex (turn-triangles '((0 1 3) (0 2 3)) 7))))

(document 'mobius_strip "Topology" "mobius_strip()" "The band with a half twist, with 5 vertices and 5 triangles."
  '()
  "homology(mobius_strip())")

(define math:mobius_strip
  (function () (build-complex (turn-triangles '((0 1 2)) 5))))

(document 'projective_plane "Topology" "projective_plane()" "The sphere with opposite points glued together, with 6 vertices and 10 triangles."
  '()
  "homology(projective_plane())")

; Vertex 6 closes a band of 5 triangles, like half an icosahedron.
(define math:projective_plane
  (function ()
    (build-complex
      (join-lists
        (turn-triangles '((0 1 3)) 5)
        (map-items (function (edge) (join-lists (sort-items < edge) '(6)))
                   '((1 2) (2 3) (3 4) (4 5) (5 1)))))))

(document 'klein_bottle "Topology" "klein_bottle()" "The closed surface without an inside, with 8 vertices and 16 triangles."
  '()
  "homology(klein_bottle())")

(define math:klein_bottle
  (function ()
    (build-complex
      '((1 2 4) (1 2 8) (1 3 6) (1 3 7) (1 4 6) (1 7 8) (2 3 4) (2 3 7)
        (2 5 7) (2 5 8) (3 4 5) (3 5 8) (3 6 8) (4 5 7) (4 6 7) (6 7 8)))))

; ---- Boundaries ----

; The sign of face in the boundary of simplex: + when the missing vertex is the first, then
; - and + in turn. 0 when it is not a face.
(define find-boundary-sign
  (function (face simplex)
    (define sign 1)
    (while (and (not (is-empty face)) (= (first face) (first simplex)))
      (set sign (- sign))
      (set face (rest face))
      (set simplex (rest simplex)))
    (if (= face (rest simplex)) sign 0)))

; One row for each face, one column for each simplex.
(define build-boundary-rows
  (function (faces simplices)
    (map-items
      (function (face)
        (map-items (function (simplex) (find-boundary-sign face simplex)) simplices))
      faces)))

(document 'boundary_matrix "Topology" "boundary_matrix(c, n)" "The boundary of each simplex of dimension n. Columns follow simplices(c, n), rows follow simplices(c, n - 1), entries are -1, 0 or 1."
  '(("c" "a complex")
    ("n" "the dimension, at least 1"))
  "boundary_matrix(complex([[1, 2, 3]]), 1)")

(define math:boundary_matrix
  (function (shape dimension)
    (expect-complex "boundary_matrix" shape)
    (define largest (find-complex-dimension shape))
    (if (not (and (is-integer dimension) (>= dimension 1) (<= dimension largest)))
        (fail "boundary_matrix needs a dimension from 1 to the dimension of the complex," (join-texts (format-value largest) ", got") (format-math dimension)))
    (build-matrix
      (build-boundary-rows (list-simplices-of-dimension shape (- dimension 1))
                           (list-simplices-of-dimension shape dimension)))))

; ---- Smith form ----

(define measure-size (function (number) (if (< number 0) (- number) number)))

; Returns (row column) of the smallest entry that is not 0, or nothing.
(define find-smallest-entry
  (function (rows)
    (define best nothing)
    (define place nothing)
    (define row 0)
    (while (not (is-empty rows))
      (define items (first rows))
      (define column 0)
      (while (not (is-empty items))
        (define item (first items))
        (if (not (= item 0))
            (do
              (define size (measure-size item))
              (if (or (= best nothing) (< size best))
                  (do (set best size) (set place (list row column))))
              ; Nothing is smaller than 1.
              (if (= size 1) (return place))))
        (set items (rest items))
        (set column (+ column 1)))
      (set rows (rest rows))
      (set row (+ row 1)))
    place))

(define subtract-row-multiple
  (function (row factor pivot)
    (if (= factor 0) row (combine-items (function (a b) (- a (* factor b))) row pivot))))

(define reduce-by-pivot
  (function (number pivot) (- number (* pivot (floor (/ number pivot))))))

; The diagonal of the Smith form, without its zeros: each number divides the next one.
; Row and column steps make a pivot that divides everything. Its row and column then go away.
(define list-invariant-factors
  (function (rows)
    (define factors '())
    (define place (find-smallest-entry rows))
    (while (not (= place nothing))
      (define at (get-second place))
      (define pivot-row (get-item-at rows (first place)))
      (define pivot (get-item-at pivot-row at))
      (define others
        (map-items
          (function (row) (subtract-row-multiple row (floor (/ (get-item-at row at) pivot)) pivot-row))
          (remove-item-at rows (first place))))
      (define is-divisible (function (number) (is-integer (/ number pivot))))
      (if (has-item (function (row) (not (= (get-item-at row at) 0))) others)
          ; A remainder is smaller than the pivot, and becomes the next pivot.
          (set rows (prepend pivot-row others))
      (if (not (has-item (function (number) (not (is-divisible number))) pivot-row))
          (do
            (define rough-rows
              (keep-items
                (function (row) (has-item (function (number) (not (is-divisible number))) row)) others))
            (if (is-empty rough-rows)
                (do
                  (set factors (prepend (measure-size pivot) factors))
                  (set rows (map-items (function (row) (remove-item-at row at)) others)))
                ; The pivot column is 0 below the pivot, so only this row changes.
                (set rows
                  (prepend (reduce-pivot-row (combine-items + pivot-row (first rough-rows)) pivot at) others))))
          (set rows (prepend (reduce-pivot-row pivot-row pivot at) others))))
      (set place (if (is-empty rows) nothing (find-smallest-entry rows))))
    (reverse-items factors)))

; Column steps: each entry of the pivot row keeps its remainder, and the pivot stays.
(define reduce-pivot-row
  (function (row pivot at)
    (combine-items
      (function (number column) (if (= column at) number (reduce-by-pivot number pivot)))
      row (count-to (count-items row)))))

(document 'smith_form "Topology" "smith_form(matrix)" "The Smith normal form of a matrix of integers: row and column steps over the integers make it diagonal, and each diagonal number divides the next."
  '(("matrix" "a matrix of integers"))
  "smith_form([[2, 4, 4], [-6, 6, 12], [10, 4, 16]])")

(define math:smith_form
  (function (matrix)
    (expect-matrix "smith_form" matrix)
    (define rows (get-matrix-rows matrix))
    (if (has-item (function (row) (has-item (function (item) (not (is-integer item))) row)) rows)
        (fail "smith_form needs whole numbers, got" (format-math matrix)))
    (define factors (list-invariant-factors rows))
    (define columns (count-to (count-items (first rows))))
    (build-matrix
      (map-items
        (function (row)
          (define factor (if (< row (count-items factors)) (get-item-at factors row) 0))
          (map-items (function (column) (if (= column row) factor 0)) columns))
        (count-to (count-items rows))))))

; ---- Homology ----

; For each dimension: (betti (torsion...)). The rank of the two boundaries gives the Betti
; number, and the invariant factors above 1 give the torsion.
(define compute-homology-groups
  (function (shape)
    (define levels (list-simplices-by-dimension shape))
    (define rank-below 0)
    (define groups '())
    (while (not (is-empty levels))
      (define factors
        (if (is-empty (rest levels)) '()
            (list-invariant-factors (build-boundary-rows (first levels) (get-second levels)))))
      (set groups
        (prepend
          (list (- (count-items (first levels)) rank-below (count-items factors))
                (keep-items (function (factor) (> factor 1)) factors))
          groups))
      (set rank-below (count-items factors))
      (set levels (rest levels)))
    (reverse-items groups)))

; (2 (2 4)) -> "Z^2 + Z/2 + Z/4"
(define format-homology-group
  (function (group)
    (define free (first group))
    (define torsion
      (map-items (function (factor) (join-texts "Z/" (format-value factor))) (get-second group)))
    (define parts
      (if (= free 0) torsion
          (prepend (if (= free 1) "Z" (join-texts "Z^" (format-value free))) torsion)))
    (if (is-empty parts) "0" (join-with " + " parts))))

(document 'euler_characteristic "Topology" "euler_characteristic(c)" "Vertices - edges + triangles - ... It is 2 for a sphere and 0 for a torus, however you cut them."
  '(("c" "a complex"))
  "euler_characteristic(sphere(2))")

(define math:euler_characteristic
  (function (shape)
    (fold-items (function (total simplices) (- (count-items simplices) total)) 0
      (reverse-items (list-simplices-by-dimension (expect-complex "euler_characteristic" shape))))))

(document 'betti "Topology" "betti(c)" "The Betti numbers: how many pieces, loops, hollows... the complex has."
  '(("c" "a complex"))
  "betti(torus())")

(define math:betti
  (function (shape)
    (build-list (map-items first (compute-homology-groups (expect-complex "betti" shape))))))

(document 'homology "Topology" "homology(c)" "The homology groups H0, H1, H2... over the integers, as texts. Z counts a hole, and Z/2 is a loop that closes to nothing once you follow it twice."
  '(("c" "a complex"))
  "homology(klein_bottle())")

(define math:homology
  (function (shape)
    (build-list
      (map-items format-homology-group (compute-homology-groups (expect-complex "homology" shape))))))

; ---- How a complex shows ----

(define simplex-names '("vertex" "edge" "triangle" "tetrahedron"))
(define plural-simplex-names '("vertices" "edges" "triangles" "tetrahedra"))

(define describe-simplex-count
  (function (dimension count)
    (join-texts (format-value count) " "
      (if (< dimension 4) (get-item-at (if (= count 1) simplex-names plural-simplex-names) dimension)
          (join-texts (if (= count 1) "simplex" "simplices") " of dimension " (format-value dimension))))))

(define show-complex
  (function (shape)
    (define counts (map-items count-items (list-simplices-by-dimension shape)))
    (define text
      (join-texts "complex: "
        (join-with ", " (combine-items describe-simplex-count (count-to (count-items counts)) counts))))
    (list 'formula text (format-latex-text text))))

(register-picture-maker 'complex show-complex)
