; Eigenvalues, eigenvectors, null spaces and the matrix exponential, all exact.
;
;   charpoly([[2, 1], [1, 2]], x)   -> x^2 - 4*x + 3
;   eigenvalues([[2, 1], [1, 2]])   -> [1, 3]
;   eigenvectors([[2, 1], [1, 2]])  -> [[1, [[-1, 1]]], [3, [[1, 1]]]]
;   nullspace([[1, 2], [2, 4]])     -> [[-2, 1]]
;   expm([[0, t], [-t, 0]])         -> [[cos(t), sin(t)], [-sin(t), cos(t)]]
;
; Entries can hold unknowns, square roots and i. Elimination treats an entry as 0 only when it
; simplifies to 0, so a formula like t - 1 counts as a pivot: results hold for t other than 1.
; Uses matrices.lisp (shapes, products, inverse) and solve.lisp (roots of the polynomial).

; ---- Cleaning entries ----

; i and square roots out of denominators, then multiplied out and simplified.
(define clean-entry
  (function (value)
    (if (is-number value) value
        (math:simplify (math:expand (rationalize-square-roots (math:rationalize_imaginary value)))))))

(define is-square-root-of-number
  (function (formula)
    (and (is-call-to '^ formula) (is-number (get-second formula)) (= (get-third formula) 1/2))))

(define find-square-root-of-number
  (function (formula)
    (if (is-square-root-of-number formula) formula
    (if (is-list formula)
        (fold-items
          (function (found part) (if (= found nothing) (find-square-root-of-number part) found))
          nothing
          (rest formula))
        nothing))))

(define maximum-rationalized-roots 4)

; 1/(1 + sqrt(2)) -> sqrt(2) - 1: multiplies top and bottom by the conjugate, one root at a time.
(define rationalize-square-roots
  (function (formula)
    (if (not (is-list formula)) formula
    (if (and (is-call-to '^ formula) (is-integer (get-third formula)) (< (get-third formula) 0)
             (not (= (find-square-root-of-number (get-second formula)) nothing)))
        (rationalize-root-denominator (get-second formula) (- (get-third formula)))
        (rebuild-formula (first formula) (map-items rationalize-square-roots (rest formula)))))))

; 1/base^exponent, with base free of square roots of numbers when it can.
(define rationalize-root-denominator
  (function (base exponent)
    (define top 1)
    (define bottom (math:expand base))
    (define steps 0)
    (while (and (< steps maximum-rationalized-roots)
                (not (= (find-square-root-of-number bottom) nothing)))
      (define root (find-square-root-of-number bottom))
      (define conjugate (math:expand (math:replace bottom root (multiply -1 root))))
      (define product (math:expand (multiply bottom conjugate)))
      ; A root that does not cancel, like in sqrt(2)*sqrt(3) + 1, stops here.
      (if (contains-variable product root) (set steps maximum-rationalized-roots)
          (do
            (set top (math:expand (multiply top conjugate)))
            (set bottom product)))
      (set steps (+ steps 1)))
    (raise (multiply top (raise bottom -1)) exponent)))

; sqrt(-t^2) -> t*i and sqrt(4*t^2) -> 2*t. Wrong by a sign for some t, so only for roots that
; come in pairs, like the two of a quadratic: the pair stays the same.
(define simplify-square-roots-of-roots
  (function (formula)
    (if (not (is-list formula)) formula
        (do
          (define parts (map-items simplify-square-roots-of-roots (rest formula)))
          (if (and (is-call-to '^ formula) (= (get-second parts) 1/2)
                   (not (is-number (first parts))))
              (take-square-factors-out (first parts))
              (rebuild-formula (first formula) parts))))))

; The square root of a product: -1 gives i, u^(2k) gives u^k, the rest stays under the root.
(define take-square-factors-out
  (function (base)
    (define factors (if (is-call-to '* base) (rest base) (list base)))
    (define outside 1)
    (define inside 1)
    (while (not (is-empty factors))
      (define factor (first factors))
      (if (and (is-number factor) (< factor 0))
          (do (set outside (multiply outside 'ⅈ))
              (set inside (multiply inside (- factor))))
      (if (and (is-call-to '^ factor) (is-integer (get-third factor))
               (= (mod-two (get-third factor)) 0))
          (set outside (multiply outside (raise (get-second factor) (/ (get-third factor) 2))))
          (set inside (multiply inside factor))))
      (set factors (rest factors)))
    (multiply outside (raise inside 1/2))))

; True when the entry is 0 once simplified. A decimal entry, from numeric roots, counts as 0
; below 1e-6.
(define is-zero-entry
  (function (value)
    (define cleaned (clean-entry value))
    (if (= cleaned 0) true
    (if (not (is-empty (list-variables cleaned))) false
        (do
          (define parts (split-complex (approximate-formula cleaned 17)))
          (if (= parts nothing) false
          (if (not (and (is-number (first parts)) (is-number (get-second parts)))) false
          (if (not (or (is-approximate (first parts)) (is-approximate (get-second parts)))) false
              (< (+ (get-size (first parts)) (get-size (get-second parts))) 1/1000000)))))))))

; ---- Characteristic polynomial ----

; Faddeev-LeVerrier: the coefficients of det(x*I - m), highest power first, for any size.
;   M1 = I, c(n-k) = -trace(A*Mk)/k, M(k+1) = A*Mk + c(n-k)*I
(define list-characteristic-coefficients
  (function (rows)
    (define size (count-items rows))
    (define identity-rows (make-identity-rows size))
    (define coefficients (list 1))
    (define current identity-rows)
    (define step 1)
    (while (<= step size)
      (define product (multiply-matrix-rows rows current))
      (define trace
        (sum-items (combine-items get-item-at product (count-to size))))
      (define coefficient (clean-entry (divide (multiply -1 trace) step)))
      (set coefficients (prepend coefficient coefficients))
      (define scaled-identity
        (map-items (function (row) (map-items (function (item) (multiply coefficient item)) row))
                   identity-rows))
      (set current
        (map-items (function (row) (map-items clean-entry row))
                   (combine-items (function (left right) (combine-items add left right))
                                  product scaled-identity)))
      (set step (+ step 1)))
    (reverse-items coefficients)))

(define build-characteristic-polynomial
  (function (rows x)
    (define coefficients (list-characteristic-coefficients rows))
    (define power (- (count-items coefficients) 1))
    (define total 0)
    (while (not (is-empty coefficients))
      (set total (add total (multiply (first coefficients) (raise x power))))
      (set coefficients (rest coefficients))
      (set power (- power 1)))
    (math:expand total)))

(document 'charpoly "Matrices" "charpoly(matrix, x)" "The characteristic polynomial det(x*I - matrix), multiplied out. Its roots are the eigenvalues."
  '(("matrix" "a square matrix, numbers or formulas")
   ("x" "the unknown of the polynomial"))
  "unknown x; charpoly([[2, 1], [1, 2]], x)")

(define math:charpoly
  (function (matrix x)
    (expect-square-matrix "charpoly" matrix)
    (if (not (is-unknown x))
        (fail "charpoly needs an unknown for the polynomial, like charpoly(m, x), got"
              (if (= x nothing) "nothing" (format-math x))))
    (if (contains-variable matrix x)
        (fail "charpoly needs an unknown that is not in the matrix, got" (format-math x)))
    (build-characteristic-polynomial (get-matrix-rows matrix) x)))

; ---- Eigenvalues ----

(define eigenvalue-unknown 'λ·eigen)

; t*[[1, 2], [3, 4]] -> t, so that the eigenvalues are those of numbers times t. Returns nothing
; when the matrix is not a formula times a matrix of numbers.
(define find-common-formula-factor
  (function (matrix)
    (define entries (fold-items join-lists '() (get-matrix-rows matrix)))
    (define nonzero (keep-items (function (item) (not (= item 0))) entries))
    (if (is-empty nonzero) (return nothing))
    (define sample (first nonzero))
    (define factor
      (if (is-call-to '* sample)
          (build-product (keep-items (function (part) (not (is-number part))) (rest sample)))
          sample))
    (if (is-number factor) (return nothing))
    (if (has-item (function (item) (not (is-number (clean-entry (divide item factor))))) entries)
        nothing
        factor)))

; True when every entry below the diagonal is 0, or every entry above it.
(define is-triangular-matrix
  (function (matrix)
    (define rows (get-matrix-rows matrix))
    (define is-zero-where
      (function (keeps)
        (not (has-item
               (function (row-and-index)
                 (has-item
                   (function (column)
                     (and (keeps (get-second row-and-index) column)
                          (not (= (get-item-at (first row-and-index) column) 0))))
                   (count-to (count-items rows))))
               (combine-items list rows (count-to (count-items rows)))))))
    (or (is-zero-where (function (row column) (> row column)))
        (is-zero-where (function (row column) (< row column))))))

(define list-diagonal-values
  (function (matrix)
    (define rows (get-matrix-rows matrix))
    (sort-real-roots
      (merge-roots '()
        (map-items clean-entry (combine-items get-item-at rows (count-to (count-items rows))))))))

(define find-eigenvalues
  (function (matrix)
    (if (is-triangular-matrix matrix) (return (list-diagonal-values matrix)))
    (define factor (find-common-formula-factor matrix))
    (if (not (= factor nothing))
        (return
          (map-items (function (value) (clean-entry (multiply value factor)))
                     (find-eigenvalues
                       (clean-matrix (scale-list (raise factor -1) matrix))))))
    (define polynomial
      (build-characteristic-polynomial (get-matrix-rows matrix) eigenvalue-unknown))
    (define roots
      (map-items (function (root) (clean-entry (simplify-square-roots-of-roots root)))
                 (solve-formula polynomial eigenvalue-unknown)))
    (sort-real-roots (merge-roots '() roots))))

(document 'eigenvalues "Matrices" "eigenvalues(matrix)" "The eigenvalues, the roots of charpoly, as a list. Each distinct value comes once. Exact when solve finds exact roots, decimals otherwise."
  '(("matrix" "a square matrix, numbers or formulas"))
  "eigenvalues([[2, 1], [1, 2]])")

(define math:eigenvalues
  (function (matrix)
    (expect-square-matrix "eigenvalues" matrix)
    (build-list (find-eigenvalues matrix))))

; ---- Null space ----

; Picks the row to pivot on: a number when one fits, as it divides without conditions.
(define choose-pivot-row
  (function (rows column)
    (define candidates
      (keep-items (function (row) (not (is-zero-entry (get-item-at row column)))) rows))
    (define numbers
      (keep-items (function (row) (is-number (clean-entry (get-item-at row column)))) candidates))
    (if (not (is-empty numbers)) (first numbers)
    (if (not (is-empty candidates)) (first candidates)
        nothing))))

; Gauss-Jordan with exact entries. Returns (column row) pairs: each row has 1 at its column and
; 0 at the columns of the other pairs.
(define reduce-rows-exactly
  (function (rows)
    (define column-count (count-items (first rows)))
    (define done '())
    (define remaining (map-items (function (row) (map-items clean-entry row)) rows))
    (define column 0)
    (while (< column column-count)
      (define at column)
      (define pivot (choose-pivot-row remaining at))
      (if (not (= pivot nothing))
          (do
            (define pivot-value (get-item-at pivot at))
            (define scaled
              (map-items (function (item) (clean-entry (divide item pivot-value))) pivot))
            (define eliminate
              (function (row)
                (define factor (get-item-at row at))
                (combine-items
                  (function (a b) (clean-entry (subtract a (multiply factor b)))) row scaled)))
            (set remaining (map-items eliminate (without-first-item remaining pivot)))
            (set done
              (join-lists
                (map-items (function (pair) (list (first pair) (eliminate (get-second pair)))) done)
                (list (list at scaled))))))
      (set column (+ column 1)))
    done))

; One basis vector per free column: 1 there, minus the pivot rows' entries at the pivot columns.
(define list-nullspace-vectors
  (function (rows)
    (define pairs (reduce-rows-exactly rows))
    (define pivot-columns (map-items first pairs))
    (define free-columns
      (keep-items (function (column) (not (contains-item pivot-columns column)))
                  (count-to (count-items (first rows)))))
    (map-items
      (function (free)
        (scale-to-whole-numbers
          (map-items
            (function (column)
              (if (= column free) 1
                  (do
                    (define found (keep-items (function (pair) (= (first pair) column)) pairs))
                    (if (is-empty found) 0
                        (clean-entry (multiply -1 (get-item-at (get-second (first found)) free)))))))
            (count-to (count-items (first rows))))))
      free-columns)))

; [1/2, 1] -> [1, 2]. Vectors with formulas stay as they are.
(define scale-to-whole-numbers
  (function (items)
    (if (has-item (function (item) (not (and (is-number item) (not (is-approximate item))))) items)
        items
        (do
          (define scale
            (fold-items (function (total item) (discrete-math 'lcm total (get-denominator item)))
                        1 items))
          (map-items (function (item) (* item scale)) items)))))

(document 'nullspace "Matrices" "nullspace(matrix)" "A basis of the vectors v with matrix*v = 0, by exact elimination. [] when only 0 fits."
  '(("matrix" "a matrix, numbers or formulas"))
  "nullspace([[1, 2], [2, 4]])")

(define math:nullspace
  (function (matrix)
    (expect-matrix "nullspace" matrix)
    (build-list (map-items build-list (list-nullspace-vectors (get-matrix-rows matrix))))))

; ---- Eigenvectors ----

; matrix - value*I, as rows.
(define shift-diagonal-rows
  (function (rows value)
    (define size (count-items rows))
    (combine-items
      (function (row index)
        (combine-items
          (function (item column) (if (= column index) (subtract item value) item))
          row (count-to size)))
      rows (count-to size))))

; ((value (vector ...)) ...), the vectors as lisp lists.
(define list-eigenpairs
  (function (matrix)
    (define rows (get-matrix-rows matrix))
    (map-items
      (function (value)
        (define vectors (list-nullspace-vectors (shift-diagonal-rows rows value)))
        ; A true eigenvalue always has a vector: none means a pivot did not simplify to 0.
        (if (is-empty vectors)
            (fail "cannot find an eigenvector for the eigenvalue" (format-math value)
                  "because matrix - value*I does not simplify to a singular matrix"))
        (list value vectors))
      (find-eigenvalues matrix))))

(document 'eigenvectors "Matrices" "eigenvectors(matrix)" "[value, [vectors]] for each eigenvalue: a basis of the vectors v with matrix*v = value*v."
  '(("matrix" "a square matrix, numbers or formulas"))
  "eigenvectors([[2, 1], [1, 2]])")

(define math:eigenvectors
  (function (matrix)
    (expect-square-matrix "eigenvectors" matrix)
    (build-list
      (map-items
        (function (pair)
          (build-list (list (first pair) (build-list (map-items build-list (get-second pair))))))
        (list-eigenpairs matrix)))))

; ---- Matrix exponential ----

(define clean-matrix
  (function (matrix)
    (build-matrix (map-items (function (row) (map-items clean-entry row))
                             (get-matrix-rows matrix)))))

; P*diag(exp(values))*P^-1, with the eigenvectors as the columns of P.
(define exponentiate-diagonalizable
  (function (pairs)
    (define columns '())
    (define exponentials '())
    (map-items
      (function (pair)
        (map-items
          (function (vector)
            (set columns (join-lists columns (list vector)))
            (set exponentials
              (join-lists exponentials (list (clean-entry (math:exp (first pair)))))))
          (get-second pair)))
      pairs)
    (define vectors (build-matrix (transpose-rows columns)))
    (define size (count-items columns))
    (define diagonal
      (build-matrix
        (map-items
          (function (index)
            (map-items (function (column) (if (= column index) (get-item-at exponentials index) 0))
                       (count-to size)))
          (count-to size))))
    (clean-matrix
      (multiply-lists (multiply-lists vectors diagonal) (clean-matrix (math:inverse vectors))))))

; For a matrix without enough eigenvectors. Each generalized eigenvector v of value, from
; nullspace((matrix - value*I)^size), has e^matrix*v = exp(value)*(v + N*v + N^2*v/2! + ...)
; with N = matrix - value*I, and the series stops before size. Then e^matrix = images * P^-1.
(define exponentiate-with-generalized-vectors
  (function (matrix values)
    (define size (count-matrix-rows matrix))
    (define columns '())
    (define images '())
    (map-items
      (function (value)
        (define nilpotent (build-matrix (shift-diagonal-rows (get-matrix-rows matrix) value)))
        (define vectors
          (list-nullspace-vectors (get-matrix-rows (raise-matrix-cleanly nilpotent size))))
        (define exponential (clean-entry (math:exp value)))
        (map-items
          (function (vector)
            (set columns (join-lists columns (list vector)))
            (set images
              (join-lists images
                (list (map-items (function (item) (clean-entry (multiply exponential item)))
                                 (sum-exponential-series nilpotent vector size))))))
          vectors))
      values)
    (if (< (count-items columns) size)
        (fail "expm needs exact eigenvalues, it found" (format-value (count-items columns))
              "independent vectors for a matrix of size" (format-value size)))
    (clean-matrix
      (multiply-lists (build-matrix (transpose-rows images))
                      (clean-matrix (math:inverse (build-matrix (transpose-rows columns))))))))

; v + N*v + N^2*v/2! + ... up to N^(count - 1), as a lisp list.
(define sum-exponential-series
  (function (nilpotent vector count)
    (define term (build-list vector))
    (define total term)
    (define step 1)
    (while (< step count)
      (set term (map-items clean-entry (rest (scale-list (/ 1 step) (multiply-lists nilpotent term)))))
      (set term (build-list term))
      (set total (add-lists total term))
      (set step (+ step 1)))
    (map-items clean-entry (rest total))))

(define raise-matrix-cleanly
  (function (matrix exponent)
    (define result matrix)
    (while (> exponent 1)
      (set result (clean-matrix (multiply-lists result matrix)))
      (set exponent (- exponent 1)))
    result))

(define count-eigenvectors
  (function (pairs)
    (sum-items (map-items (function (pair) (count-items (get-second pair))) pairs))))

(document 'expm "Matrices" "expm(matrix)" "The matrix exponential e^matrix, exact. Also for matrices without enough eigenvectors, like [[1, 1], [0, 1]]."
  '(("matrix" "a square matrix, numbers or formulas"))
  "unknown t; expm([[0, t], [-t, 0]])")

(define math:expm
  (function (matrix)
    (expect-square-matrix "expm" matrix)
    (define pairs (list-eigenpairs matrix))
    (if (= (count-eigenvectors pairs) (count-matrix-rows matrix))
        (exponentiate-diagonalizable pairs)
        (exponentiate-with-generalized-vectors matrix (map-items first pairs)))))
