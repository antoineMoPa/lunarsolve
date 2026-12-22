; Linear algebra on exact vectors [1, 2] and matrices [[1, 2], [3, 4]].
; Entries can be numbers or formulas. Elimination needs numbers, determinants and inverses
; of matrices with unknowns work up to 4x4.

; ---- Shapes ----

(define is-math-list (function (value) (is-call-to '[] value)))

(define is-vector
  (function (value)
    (and (is-math-list value) (not (has-item is-math-list (rest value))))))

(define count-vector-items (function (vector) (- (count-items vector) 1)))

(define is-matrix
  (function (value)
    (if (not (and (is-math-list value) (> (count-items value) 1))) false
        (if (not (is-vector (get-second value))) false
            (not (has-item
                   (function (row)
                     (not (and (is-vector row)
                               (= (count-items row) (count-items (get-second value))))))
                   (rest value)))))))

(define count-matrix-rows (function (matrix) (count-items (rest matrix))))
(define count-matrix-columns (function (matrix) (count-vector-items (get-second matrix))))
(define is-square-matrix
  (function (value)
    (and (is-matrix value) (= (count-matrix-rows value) (count-matrix-columns value)))))

(define describe-shape
  (function (value)
    (if (is-matrix value)
        (join-texts (format-value (count-matrix-rows value)) "x"
                    (format-value (count-matrix-columns value)) " matrix")
    (if (is-vector value)
        (join-texts "vector of " (format-value (count-vector-items value)))
        (join-texts "value " (format-math value))))))

(define expect-vector
  (function (name value)
    (if (not (is-vector value)) (fail name "expects a vector, got" (describe-shape value)))
    value))

(define expect-matrix
  (function (name value)
    (if (not (is-matrix value)) (fail name "expects a matrix, got" (describe-shape value)))
    value))

(define expect-square-matrix
  (function (name value)
    (if (not (is-square-matrix value))
        (fail name "expects a square matrix, got" (describe-shape value)))
    value))

; ---- Plain lists ----
; The helpers below work on ordinary lists: a matrix is a list of rows, a row a list of items.

(define get-matrix-rows (function (matrix) (map-items rest (rest matrix))))
(define build-matrix (function (rows) (build-list (map-items build-list rows))))

; Positions start at 0.
(define get-item-at
  (function (items position)
    (while (> position 0)
      (set items (rest items))
      (set position (- position 1)))
    (first items)))

(define remove-item-at
  (function (items position)
    (define kept '())
    (define index 0)
    (while (not (is-empty items))
      (if (not (= index position)) (set kept (prepend (first items) kept)))
      (set items (rest items))
      (set index (+ index 1)))
    (reverse-items kept)))

(define combine-items
  (function (combine left right)
    (define result '())
    (while (not (is-empty left))
      (set result (prepend (combine (first left) (first right)) result))
      (set left (rest left))
      (set right (rest right)))
    (reverse-items result)))

(define make-row-of
  (function (count item)
    (define items '())
    (while (> count 0)
      (set items (prepend item items))
      (set count (- count 1)))
    items))

(define transpose-rows
  (function (rows)
    (define columns '())
    (while (not (is-empty (first rows)))
      (set columns (prepend (map-items first rows) columns))
      (set rows (map-items rest rows)))
    (reverse-items columns)))

(define sum-items
  (function (items) (fold-items add 0 items)))

(define multiply-and-sum
  (function (left right) (sum-items (combine-items multiply left right))))

(define are-all-numbers
  (function (rows)
    (not (has-item (function (row) (has-item (function (item) (not (is-number item))) row))
                   rows))))

(define make-identity-rows
  (function (size)
    (define rows '())
    (define index (- size 1))
    (while (>= index 0)
      (define at index)
      (set rows
        (prepend (map-items (function (column) (if (= column at) 1 0)) (count-to size)) rows))
      (set index (- index 1)))
    rows))

; (0 1 ... size-1)
(define count-to
  (function (size)
    (define items '())
    (define index (- size 1))
    (while (>= index 0)
      (set items (prepend index items))
      (set index (- index 1)))
    items))

; ---- Operators on lists ----

(define add-lists
  (function (left right)
    ; 0 is also the zero vector: -v is 0 - v, and sum starts from 0.
    (if (= left 0) (return right))
    (if (= right 0) (return left))
    (if (not (and (is-math-list left) (is-math-list right)))
        (fail "cannot calculate with" (format-math (if (is-math-list left) left right))))
    (if (not (= (count-items left) (count-items right)))
        (fail "cannot add a" (describe-shape left) "and a" (describe-shape right)))
    (prepend '[] (combine-items add (rest left) (rest right)))))

(define scale-list
  (function (scalar items)
    (prepend '[] (map-items (function (item) (multiply scalar item)) (rest items)))))

(define multiply-matrix-rows
  (function (left-rows right-rows)
    (define right-columns (transpose-rows right-rows))
    (map-items
      (function (row) (map-items (function (column) (multiply-and-sum row column)) right-columns))
      left-rows)))

(define fail-multiplication
  (function (left right)
    (fail "cannot multiply a" (describe-shape left) "by a" (describe-shape right))))

(define multiply-lists
  (function (left right)
    (if (not (is-math-list left)) (scale-list left right)
    (if (not (is-math-list right)) (scale-list right left)
    (if (and (is-matrix left) (is-matrix right))
        (if (= (count-matrix-columns left) (count-matrix-rows right))
            (build-matrix (multiply-matrix-rows (get-matrix-rows left) (get-matrix-rows right)))
            (fail-multiplication left right))
    (if (and (is-matrix left) (is-vector right))
        (if (= (count-matrix-columns left) (count-vector-items right))
            (build-list (map-items (function (row) (multiply-and-sum row (rest right)))
                                   (get-matrix-rows left)))
            (fail-multiplication left right))
    (if (and (is-vector left) (is-matrix right))
        (if (= (count-vector-items left) (count-matrix-rows right))
            (build-list (map-items (function (column) (multiply-and-sum (rest left) column))
                                   (transpose-rows (get-matrix-rows right))))
            (fail-multiplication left right))
    (if (and (is-vector left) (is-vector right))
        ; u*v is the dot product, as M*v is a matrix product.
        (if (= (count-items left) (count-items right))
            (multiply-and-sum (rest left) (rest right))
            (fail-multiplication left right))
        (fail-multiplication left right)))))))))

; a .* b, a ./ b and a .^ b: item by item. A number or a formula goes with every item.
(define combine-pointwise
  (function (combine left right)
    (define combine-each (function (a b) (combine-pointwise combine a b)))
    (if (not (or (is-math-list left) (is-math-list right))) (combine left right)
    (if (not (is-math-list left))
        (build-list (map-items (function (item) (combine-each left item)) (rest right)))
    (if (not (is-math-list right))
        (build-list (map-items (function (item) (combine-each item right)) (rest left)))
        (do
          (if (not (have-same-shape left right))
              (fail "item by item needs the same shape on both sides, got a"
                    (describe-shape left) "and a" (describe-shape right)))
          (build-list (combine-items combine-each (rest left) (rest right)))))))))

(define have-same-shape
  (function (left right)
    (if (not (and (is-math-list left) (is-math-list right)))
        (and (not (is-math-list left)) (not (is-math-list right)))
        (and (= (count-items left) (count-items right))
             (not (contains-item (combine-items have-same-shape (rest left) (rest right)) false))))))

(define multiply-pointwise (function (left right) (combine-pointwise multiply left right)))
(define divide-pointwise (function (left right) (combine-pointwise divide left right)))
(define raise-pointwise (function (left right) (combine-pointwise raise left right)))

; M^n for an integer n. A negative n goes through the inverse.
(define raise-matrix
  (function (matrix exponent)
    (expect-square-matrix "a matrix power" matrix)
    (if (not (is-integer exponent))
        (fail "a matrix power needs an integer, got" (format-math exponent)))
    (define base (if (< exponent 0) (math:inverse matrix) matrix))
    (define remaining (if (< exponent 0) (- exponent) exponent))
    (define result (math:identity (count-matrix-rows matrix)))
    (while (> remaining 0)
      (if (= (mod-two remaining) 1) (set result (multiply-lists result base)))
      (set base (multiply-lists base base))
      (set remaining (floor (/ remaining 2))))
    result))

(define mod-two (function (number) (- number (* 2 (floor (/ number 2))))))

; ---- Vectors ----

(document 'dot "Matrices" "dot(u, v)" "The dot product of two vectors, like u*v."
  '(("u" "a vector")
   ("v" "a vector of the same length"))
  "dot([1, 2, 3], [4, 5, 6])")

(define math:dot
  (function (u v)
    (expect-vector "dot" u)
    (expect-vector "dot" v)
    (if (not (= (count-items u) (count-items v)))
        (fail "dot needs vectors of the same size, got" (describe-shape u) "and" (describe-shape v)))
    (multiply-and-sum (rest u) (rest v))))

(document 'cross "Matrices" "cross(u, v)" "The cross product of two vectors of 3 items."
  '(("u" "a vector of 3 items")
   ("v" "a vector of 3 items"))
  "cross([1, 0, 0], [0, 1, 0])")

(define math:cross
  (function (u v)
    (if (not (and (is-vector u) (is-vector v) (= (count-items u) 4) (= (count-items v) 4)))
        (fail "cross needs two vectors of 3 items, got" (describe-shape u) "and"
              (describe-shape v)))
    (define u1 (get-item-at u 1)) (define u2 (get-item-at u 2)) (define u3 (get-item-at u 3))
    (define v1 (get-item-at v 1)) (define v2 (get-item-at v 2)) (define v3 (get-item-at v 3))
    (build-list
      (list (subtract (multiply u2 v3) (multiply u3 v2))
            (subtract (multiply u3 v1) (multiply u1 v3))
            (subtract (multiply u1 v2) (multiply u2 v1))))))

(document 'norm "Matrices" "norm(v)" "The length of a vector."
  '(("v" "a vector"))
  "norm([3, 4])")

; sqrt of the sum of the squares. norm([3, 4]) is 5.
(define math:norm
  (function (v)
    (expect-vector "norm" v)
    (math:sqrt (multiply-and-sum (rest v) (rest v)))))

; ---- Building and measuring ----

(document 'identity "Matrices" "identity(size)" "The identity matrix."
  '(("size" "rows and columns, a positive integer"))
  "identity(3)")

(define math:identity
  (function (size)
    (if (not (and (is-integer size) (> size 0)))
        (fail "identity expects a positive integer, got" (format-math size)))
    (build-matrix (make-identity-rows size))))

(document 'zeros "Matrices" "zeros(rows, columns)" "A matrix of zeros."
  '(("rows" "a positive integer")
   ("columns" "a positive integer"))
  "zeros(2, 3)")

(define math:zeros
  (function (row-count column-count)
    (if (not (and (is-integer row-count) (> row-count 0)
                  (is-integer column-count) (> column-count 0)))
        (fail "zeros expects two positive integers"))
    (build-matrix (make-row-of row-count (make-row-of column-count 0)))))

(document 'size "Matrices" "size(value)" "[rows, columns] of a matrix, [items] of a vector."
  '(("value" "a matrix or a vector"))
  "size([[1, 2, 3], [4, 5, 6]])")

(define math:size
  (function (value)
    (if (is-matrix value) (build-list (list (count-matrix-rows value) (count-matrix-columns value)))
    (if (is-vector value) (build-list (list (count-vector-items value)))
        (fail "size expects a vector or a matrix, got" (describe-shape value))))))

(document 'transpose "Matrices" "transpose(matrix)" "Swaps rows and columns."
  '(("matrix" "a matrix"))
  "transpose([[1, 2, 3], [4, 5, 6]])")

(define math:transpose
  (function (matrix)
    (expect-matrix "transpose" matrix)
    (build-matrix (transpose-rows (get-matrix-rows matrix)))))

(document 'trace "Matrices" "trace(matrix)" "The sum of the diagonal."
  '(("matrix" "a square matrix"))
  "trace([[1, 2], [3, 4]])")

(define math:trace
  (function (matrix)
    (expect-square-matrix "trace" matrix)
    (sum-items
      (combine-items get-item-at (get-matrix-rows matrix) (count-to (count-matrix-rows matrix))))))

(document 'matmul "Matrices" "matmul(left, right)" "The matrix product, like left * right."
  '(("left" "a matrix")
   ("right" "a matrix or a vector"))
  "matmul([[1, 2], [3, 4]], [1, 1])")

(define math:matmul
  (function (left right)
    (expect-matrix "matmul" left)
    (if (not (or (is-matrix right) (is-vector right)))
        (fail "matmul expects a matrix and a matrix or a vector"))
    (multiply-lists left right)))

; ---- Determinant ----

; Gaussian elimination on numbers. Each step turns the matrix into a smaller one.
(define compute-numeric-determinant
  (function (rows)
    (define result 1)
    (while (not (is-empty rows))
      (define candidates
        (keep-items (function (row) (not (= (first row) 0))) rows))
      (if (is-empty candidates) (return 0))
      (define pivot (first candidates))
      (if (not (= (first rows) pivot)) (set result (- result)))
      (set result (* result (first pivot)))
      (define others (without-first-item rows pivot))
      (set rows
        (map-items
          (function (row)
            (define factor (/ (first row) (first pivot)))
            (combine-items (function (a b) (- a (* factor b))) (rest row) (rest pivot)))
          others)))
    result))

; Removes the first item equal to the target.
(define without-first-item
  (function (items target)
    (define kept '())
    (define found false)
    (while (not (is-empty items))
      (if (and (not found) (= (first items) target))
          (set found true)
          (set kept (prepend (first items) kept)))
      (set items (rest items)))
    (reverse-items kept)))

; Expands along the first row. Fine for unknowns up to 4x4.
(define compute-cofactor-determinant
  (function (rows)
    (if (is-empty rows) 1
        (do
          (define total 0)
          (define minor-rows (map-items (function (row) row) (rest rows)))
          (define column 0)
          (while (< column (count-items (first rows)))
            (define at column)
            (define term
              (multiply (get-item-at (first rows) column)
                        (compute-cofactor-determinant
                          (map-items (function (row) (remove-item-at row at)) minor-rows))))
            (set total (if (= (mod-two column) 0) (add total term) (subtract total term)))
            (set column (+ column 1)))
          total))))

(define maximum-symbolic-size 4)

(define compute-determinant
  (function (rows)
    (if (are-all-numbers rows) (compute-numeric-determinant rows)
    (if (<= (count-items rows) maximum-symbolic-size) (compute-cofactor-determinant rows)
        (fail "det with unknowns works up to 4x4 matrices")))))

(document 'det "Matrices" "det(matrix)" "The determinant."
  '(("matrix" "a square matrix, numbers or formulas"))
  "det([[1, 2], [3, 4]])")

(define math:det
  (function (matrix)
    (expect-square-matrix "det" matrix)
    (compute-determinant (get-matrix-rows matrix))))

; ---- Elimination ----

; Gauss-Jordan on numbers, on the first pivot-columns columns. Returns the reduced pivot rows.
(define reduce-rows
  (function (rows pivot-columns)
    (define done '())
    (define remaining rows)
    (define column 0)
    (while (< column pivot-columns)
      (define at column)
      (define candidates
        (keep-items (function (row) (not (= (get-item-at row at) 0))) remaining))
      (if (not (is-empty candidates))
          (do
            (define pivot (first candidates))
            (define scaled
              (map-items (function (item) (/ item (get-item-at pivot at))) pivot))
            (define eliminate
              (function (row)
                (define factor (get-item-at row at))
                (combine-items (function (a b) (- a (* factor b))) row scaled)))
            (set remaining (map-items eliminate (without-first-item remaining pivot)))
            (set done (join-lists (map-items eliminate done) (list scaled)))))
      (set column (+ column 1)))
    done))

(define expect-number-rows
  (function (name matrix)
    (if (not (are-all-numbers (get-matrix-rows matrix)))
        (fail name "works with numbers only, not unknowns"))
    matrix))

(document 'rank "Matrices" "rank(matrix)" "How many rows are independent."
  '(("matrix" "a matrix of numbers"))
  "rank([[1, 2], [2, 4]])")

(define math:rank
  (function (matrix)
    (expect-matrix "rank" matrix)
    (expect-number-rows "rank" matrix)
    (count-items (reduce-rows (get-matrix-rows matrix) (count-matrix-columns matrix)))))

(document 'rref "Matrices" "rref(matrix)"
  "Gauss-Jordan reduction: the reduced row echelon form. Each pivot is 1, alone in its column."
  '(("matrix" "a matrix of numbers, often a system with its right side as the last column"))
  "rref([[1, 2, 3], [4, 5, 6], [7, 8, 10]])")

; The pivot rows from reduce-rows, then rows of zeros up to the matrix's size.
(define math:rref
  (function (matrix)
    (expect-matrix "rref" matrix)
    (expect-number-rows "rref" matrix)
    (define columns (count-matrix-columns matrix))
    (define reduced (reduce-rows (get-matrix-rows matrix) columns))
    (define zero-rows
      (map-items (function (index) (make-row-of columns 0))
                 (count-to (- (count-matrix-rows matrix) (count-items reduced)))))
    (build-matrix (join-lists reduced zero-rows))))

; The adjugate over the determinant, for matrices with unknowns.
(define invert-symbolic-rows
  (function (rows)
    (define determinant (compute-determinant rows))
    (define size (count-items rows))
    (if (= determinant 0) (fail "the matrix has no inverse"))
    (define cofactors
      (map-items
        (function (i)
          (map-items
            (function (j)
              (define minor
                (compute-determinant
                  (map-items (function (row) (remove-item-at row j))
                             (remove-item-at rows i))))
              (if (= (mod-two (+ i j)) 0) minor (multiply -1 minor)))
            (count-to size)))
        (count-to size)))
    (define scale (raise determinant -1))
    (map-items (function (row) (map-items (function (item) (multiply item scale)) row))
               (transpose-rows cofactors))))

(document 'inverse "Matrices" "inverse(matrix)" "The inverse matrix."
  '(("matrix" "a square matrix with a determinant other than 0"))
  "inverse([[1, 2], [3, 4]])")

(define math:inverse
  (function (matrix)
    (expect-square-matrix "inverse" matrix)
    (define rows (get-matrix-rows matrix))
    (define size (count-items rows))
    (if (not (are-all-numbers rows))
        (build-matrix (invert-symbolic-rows rows))
        (build-matrix (invert-number-rows rows)))))

; Gauss-Jordan on [rows | identity], for square matrices of numbers.
(define invert-number-rows
  (function (rows)
    (define size (count-items rows))
    (define reduced
      (reduce-rows (combine-items join-lists rows (make-identity-rows size)) size))
    (if (< (count-items reduced) size) (fail "the matrix has no inverse"))
    (map-items (function (row) (rest-items row size)) reduced)))

; Drops the first count items.
(define rest-items
  (function (items count)
    (while (> count 0)
      (set items (rest items))
      (set count (- count 1)))
    items))

; ---- Pseudo-inverse ----

; The column of the leading 1 in a row from reduce-rows.
(define find-pivot-column
  (function (row)
    (define column 0)
    (while (= (first row) 0)
      (set row (rest row))
      (set column (+ column 1)))
    column))

(document 'pinv "Matrices" "pinv(matrix)"
  "The Moore-Penrose pseudo-inverse, exact. It gives the least-squares solution x = pinv(A)*b, the shortest one when there are many."
  '(("matrix" "a matrix of numbers, of any shape and rank"))
  "pinv([[1, 2], [2, 4], [3, 6]])")

; A = C*F, with F the pivot rows of rref(A) and C the pivot columns of A.
; Then pinv(A) = F^T (F F^T)^-1 (C^T C)^-1 C^T.
(define math:pinv
  (function (matrix)
    (expect-matrix "pinv" matrix)
    (expect-number-rows "pinv" matrix)
    (define rows (get-matrix-rows matrix))
    (define reduced (reduce-rows rows (count-matrix-columns matrix)))
    (if (is-empty reduced)
        (return (build-matrix
                  (map-items (function (index) (make-row-of (count-matrix-rows matrix) 0))
                             (count-to (count-matrix-columns matrix))))))
    (define columns (transpose-rows rows))
    (define pivot-columns
      (map-items (function (row) (get-item-at columns (find-pivot-column row))) reduced))
    (define reduced-columns (transpose-rows reduced))
    (define right-inverse
      (multiply-matrix-rows reduced-columns
        (invert-number-rows (multiply-matrix-rows reduced reduced-columns))))
    (define left-inverse
      (multiply-matrix-rows
        (invert-number-rows (multiply-matrix-rows pivot-columns (transpose-rows pivot-columns)))
        pivot-columns))
    (build-matrix (multiply-matrix-rows right-inverse left-inverse))))

; solve(A, b) finds x with A*x = b. b is a vector, or a matrix with one column per solution.
; math:solve (solve.lisp) calls it for a matrix.
(define solve-linear-matrix
  (function (matrix target)
    (expect-square-matrix "solve" matrix)
    (if (not (or (is-vector target) (is-matrix target)))
        (fail "solve expects a vector or a matrix on the right, got" (describe-shape target)))
    (define size (count-matrix-rows matrix))
    (if (not (= size (if (is-vector target) (count-vector-items target) (count-matrix-rows target))))
        (fail "solve needs as many rows on the right as in the matrix, got"
              (describe-shape matrix) "and" (describe-shape target)))
    (define rows (get-matrix-rows matrix))
    (if (not (are-all-numbers rows))
        (return (multiply-lists (math:inverse matrix) target)))
    (define target-rows
      (if (is-vector target) (map-items (function (item) (list item)) (rest target))
          (get-matrix-rows target)))
    (expect-number-rows "solve" (build-matrix target-rows))
    (define reduced (reduce-rows (combine-items join-lists rows target-rows) size))
    (if (< (count-items reduced) size) (fail "the system has no single solution"))
    (define solutions (map-items (function (row) (rest-items row size)) reduced))
    (if (is-vector target) (build-list (map-items first solutions)) (build-matrix solutions))))
