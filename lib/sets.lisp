; Sets: finite ones, and unions of intervals of real numbers.
;
;   (set a b c)                        different items. Numbers go from the smallest up
;   (intervals piece...)               from left to right, without overlaps
;   piece: ([] low high has-low has-high)   has-low tells if low itself belongs to the piece
;
; A finite set of real numbers also has pieces: [a, a] for each item. So union, intersect and
; difference work on pieces: between two neighbor bounds, a set holds everything or nothing.

(load "logic.lisp")

(define empty-set '(set))
(define build-all-reals (function () (list 'intervals (list '[] '(* -1 ∞) '∞ false false))))

(define expect-set
  (function (name value)
    (if (is-call-to '[] value) (build-set (rest value))
    (if (is-set value) value
        (fail name "expects a set, like {1, 2, 3}, got" (format-math value))))))

(define find-real-value
  (function (value)
    (if (is-infinity value) (return 10000000000000000000000000000000))
    (if (is-minus-infinity value) (return -10000000000000000000000000000000))
    (if (not (is-formula value)) (return nothing))
    (define number (if (is-number value) value (approximate-formula value 15)))
    (if (is-number number) number nothing)))

; ---- Finite sets ----

(define is-same-item
  (function (left right)
    (or (= left right)
        (and (is-list left) (is-list right) (= (equate left right) true))
        (and (is-formula left) (is-formula right) (= (equate left right) true)))))

(define holds-item (function (items value) (has-item (function (item) (is-same-item item value)) items)))

(define build-set
  (function (items)
    (define different
      (reverse-items (fold-items (function (kept item) (if (holds-item kept item) kept (prepend item kept))) '() items)))
    (prepend 'set
      (sort-items
        (function (left right)
          (define left-number (find-real-value left))
          (define right-number (find-real-value right))
          (if (and (not (= left-number nothing)) (not (= right-number nothing))) (< left-number right-number)
          (if (= left-number nothing) (and (= right-number nothing) (< (format-math left) (format-math right)))
              true)))
        different))))

(define collect-values
  (function (source test compute)
    (map-items compute (keep-items (function (item) (check-condition (test item))) (get-list-items source)))))

; [k^2 for k in 1..5], and the same with { }
(define collect-list (function (source test compute) (build-list (collect-values source test compute))))
(define collect-set (function (source test compute) (build-set (collect-values source test compute))))

; ---- Pieces ----

(define list-pieces
  (function (value)
    (if (is-call-to 'intervals value) (rest value)
        (map-items (function (item) (list '[] item item true true)) (rest value)))))

(define get-low (function (piece) (get-second piece)))
(define get-high (function (piece) (get-third piece)))
(define has-low (function (piece) (get-item-at piece 3)))
(define has-high (function (piece) (get-item-at piece 4)))

(define has-pieces
  (function (value)
    (or (is-call-to 'intervals value)
        (not (has-item (function (item) (= (find-real-value item) nothing)) (rest value))))))

; A set with intervals only where it needs them.
(define build-from-pieces
  (function (pieces)
    (if (has-item (function (piece) (not (= (get-low piece) (get-high piece)))) pieces)
        (prepend 'intervals pieces)
        (prepend 'set (map-items get-low pieces)))))

(define is-in-piece
  (function (number piece)
    (define low (find-real-value (get-low piece)))
    (define high (find-real-value (get-high piece)))
    (or (and (> number low) (< number high))
        (and (= number low) (has-low piece))
        (and (= number high) (has-high piece)))))

; Keeps the points where holds is true. It gets a decimal position, and the exact bound or nothing.
; Between two neighbor bounds it must not change.
(define build-set-where
  (function (bounds holds)
    (define sorted
      (get-list-items (remove-from-set (build-set bounds) '((* -1 ∞) ∞))))
    (define pieces '())
    (define open nothing)
    (define close-piece
      (function (bound includes)
        (if (not (= open nothing))
            (do (set pieces (prepend (list '[] (first open) bound (get-second open) includes) pieces))
                (set open nothing)))))
    (define previous '(* -1 ∞))
    (define visit
      (function (bound)
        ; The stretch before this bound.
        (if (holds (pick-between previous bound) nothing)
            (if (= open nothing) (set open (list previous false)))
            (close-piece previous true))
        (if (not (is-infinity bound))
            (if (holds (find-real-value bound) bound)
                (if (= open nothing) (set open (list bound true)))
                (close-piece bound false)))
        (set previous bound)))
    (map-items visit sorted)
    (visit '∞)
    (close-piece '∞ false)
    (build-from-pieces (reverse-items pieces))))

(define remove-from-set
  (function (value removed)
    (prepend 'set (keep-items (function (item) (not (contains-item removed item))) (rest value)))))

; A number between two bounds, simple when it can be.
(define pick-between
  (function (low high)
    (if (and (is-minus-infinity low) (is-infinity high)) 0
    (if (is-minus-infinity low) (- (floor (find-real-value high)) 1)
    (if (is-infinity high) (+ (floor (find-real-value low)) 1)
        (do
          (define start (find-real-value low))
          (define end (find-real-value high))
          (define whole (+ (floor start) 1))
          (if (< whole end) whole (/ (+ start end) 2))))))))

(define pick-from-set
  (function (value)
    (if (is-call-to 'set value) (return (get-second value)))
    (define piece (get-second value))
    (if (= (get-low piece) (get-high piece)) (get-low piece) (pick-between (get-low piece) (get-high piece)))))

(define list-set-bounds
  (function (value)
    (fold-items (function (found piece) (join-lists found (list (get-low piece) (get-high piece)))) '() (list-pieces value))))

(define holds-number
  (function (value number) (has-item (function (piece) (is-in-piece number piece)) (list-pieces value))))

; keeps tells if a point belongs to the result, from its presence in left and in right.
(define combine-sets
  (function (name left right keeps)
    (set left (expect-set name left))
    (set right (expect-set name right))
    (if (and (is-call-to 'set left) (is-call-to 'set right))
        (return
          (build-set
            (keep-items (function (item) (keeps (holds-item (rest left) item) (holds-item (rest right) item)))
              (join-lists (rest left) (rest right))))))
    (if (not (and (has-pieces left) (has-pieces right)))
        (fail name "can mix intervals only with sets of real numbers"))
    (build-set-where (join-lists (list-set-bounds left) (list-set-bounds right))
      (function (number bound) (keeps (holds-number left number) (holds-number right number))))))

; ---- What programs call ----

(document 'union "Sets" "union(a, b)" "What is in a, in b, or in both."
  '(("a, b" "sets, lists or intervals"))
  "union({1, 2}, {2, 3})")

(define math:union
  (function (left right) (combine-sets "union" left right (function (a b) (or a b)))))

(define intersect-sets
  (function (left right) (combine-sets "intersect" left right (function (a b) (and a b)))))

(document 'difference "Sets" "difference(a, b)" "What is in a and not in b."
  '(("a, b" "sets, lists or intervals"))
  "difference({1, 2, 3}, {2})")

(define math:difference
  (function (left right) (combine-sets "difference" left right (function (a b) (and a (not b))))))

(document 'symmetric_difference "Sets" "symmetric_difference(a, b)" "What is in a or in b, but not in both."
  '(("a, b" "sets, lists or intervals"))
  "symmetric_difference({1, 2}, {2, 3})")

(define math:symmetric_difference
  (function (left right) (combine-sets "symmetric_difference" left right (function (a b) (not (= a b))))))

(document 'complement "Sets" "complement(a)" "The real numbers that are not in a."
  '(("a" "a set of real numbers, or an interval"))
  "complement(interval(0, 1))")

(define math:complement (function (value) (math:difference (build-all-reals) value)))

(document 'reals "Sets" "reals" "All the real numbers, as a set."
  '()
  "difference(reals, {0})")

(define math:reals (build-all-reals))

(define build-interval
  (function (name low high includes)
    (define start (find-real-value low))
    (define end (find-real-value high))
    (if (or (= start nothing) (= end nothing)) (fail name "needs real numbers or infinity as bounds"))
    (if (or (> start end) (and (= start end) (not includes))) empty-set
    (if (= start end) (list 'set low)
        (list 'intervals
          (list '[] low high (and includes (not (is-infinite low))) (and includes (not (is-infinite high)))))))))

(document 'interval "Sets" "interval(a, b)" "The numbers from a to b, with a and b. Infinity works as a bound."
  '(("a, b" "real numbers, or infinity"))
  "interval(0, 1)")

(define math:interval (function (low high) (build-interval "interval" low high true)))

(document 'open_interval "Sets" "open_interval(a, b)" "The numbers between a and b, without a and b."
  '(("a, b" "real numbers, or infinity"))
  "open_interval(0, 1)")

(define math:open_interval (function (low high) (build-interval "open_interval" low high false)))

(document 'is_subset "Sets" "is_subset(a, b)" "True when b holds everything that a holds."
  '(("a, b" "sets, lists or intervals"))
  "is_subset({1, 2}, {1, 2, 3})")

(define math:is_subset (function (left right) (= (math:difference left right) empty-set)))

(define maximum-power-set-items 12)

(document 'subsets "Sets" "subsets(a)" "Every subset of a, from the empty one to a itself."
  '(("a" "a finite set of up to 12 items"))
  "subsets({1, 2, 3})")

(define math:subsets
  (function (value)
    (define items (rest (expect-finite-set "subsets" value)))
    (if (> (count-items items) maximum-power-set-items)
        (fail "subsets lists up to" maximum-power-set-items "items, because n items have 2^n subsets"))
    (define found
      (fold-items
        (function (lists item) (join-lists lists (map-items (function (kept) (join-lists kept (list item))) lists)))
        '(()) items))
    (define by-size '())
    (define size 0)
    (while (<= size (count-items items))
      (set by-size (join-lists by-size (keep-items (function (kept) (= (count-items kept) size)) found)))
      (set size (+ size 1)))
    (prepend 'set (map-items (function (kept) (prepend 'set kept)) by-size))))

(define expect-finite-set
  (function (name value)
    (define found (expect-set name value))
    (if (not (is-call-to 'set found)) (fail name "expects a finite set, got" (format-math value)))
    found))

(document 'cartesian "Sets" "cartesian(a, b)" "Every pair [x, y] with x in a and y in b."
  '(("a, b" "finite sets or lists"))
  "cartesian({1, 2}, {3, 4})")

(define math:cartesian
  (function (left right)
    (define seconds (rest (expect-finite-set "cartesian" right)))
    (build-set
      (fold-items
        (function (pairs x) (join-lists pairs (map-items (function (y) (list '[] x y)) seconds)))
        '() (rest (expect-finite-set "cartesian" left))))))

(document 'to_set "Sets" "to_set(list)" "The different items of a list, as a set."
  '(("list" "a list"))
  "to_set([3, 1, 3, 2])")

(define math:to_set (function (value) (expect-set "to_set" value)))

(document 'to_list "Sets" "to_list(set)" "The items of a finite set, as a list."
  '(("set" "a finite set"))
  "to_list({3, 1, 2})")

(define math:to_list (function (value) (build-list (rest (expect-finite-set "to_list" value)))))

; ---- Membership and equality ----

; x in set: true, false, or (in x set) when an unknown decides.
(define is-member
  (function (value set-or-list)
    (define holder (if (is-call-to '[] set-or-list) (prepend 'set (rest set-or-list)) (expect-set "in" set-or-list)))
    (if (is-call-to 'intervals holder)
        (do
          (define number (find-real-value value))
          (if (not (= number nothing)) (holds-number holder number)
          (if (= holder (build-all-reals)) (or (is-formula value) false)
          (if (and (is-formula value) (not (is-empty (list-variables value)))) (list 'in value holder)
              false))))
    (if (holds-item (rest holder) value) true
    (if (has-item (function (item) (is-undecided (equate item value))) (rest holder)) (list 'in value holder)
        false)))))

(define is-undecided (function (value) (or (is-comparison value) (is-logic-call value))))

(define are-equal-sets
  (function (left right) (and (math:is_subset left right) (math:is_subset right left))))

; ---- Writing ----

(define write-set
  (function (value format-part open close join-sets left right)
    (if (is-call-to 'set value) (return (join-texts open (join-with ", " (map-items format-part (rest value))) close)))
    (define points (keep-items (function (piece) (= (get-low piece) (get-high piece))) (rest value)))
    (define write-piece
      (function (piece)
        (if (= (get-low piece) (get-high piece)) (join-texts open (format-part (get-low piece)) close)
            (join-texts left (if (has-low piece) "[" "(") (format-part (get-low piece)) ", " (format-part (get-high piece))
                        right (if (has-high piece) "]" ")")))))
    (join-with join-sets (map-items write-piece (rest value)))))

(define format-set
  (function (value)
    (if (= value (build-all-reals)) "reals" (write-set value format-math "{" "}" " or " "" ""))))

(define format-latex-set
  (function (value)
    (if (= value empty-set) "\\varnothing"
    (if (= value (build-all-reals)) "\\mathbb{R}"
        (write-set value format-latex "\\left\\{" "\\right\\}" " \\cup " "\\left" "\\right")))))

(register-shown-kind 'set format-set format-latex-set)
(register-shown-kind 'intervals format-set format-latex-set)

; ---- Venn diagrams ----

(define maximum-venn-items 30)

(document 'venn "Sets" "venn(a, b)" "Draws two finite sets as circles, with what they share in the middle."
  '(("a, b" "finite sets or lists"))
  "venn({1, 2, 3, 4}, {3, 4, 5})")

(define math:venn
  (function (left right)
    (define a (expect-finite-set "venn" left))
    (define b (expect-finite-set "venn" right))
    (define shared (intersect-sets a b))
    (if (> (+ (count-items a) (count-items b)) maximum-venn-items) (fail "venn draws up to" maximum-venn-items "items"))
    (define picture (build-geometry-picture
      (join-lists (list (list 'circle '([] -3/2 0) 9) (list 'circle '([] 3/2 0) 9))
        (join-lists (place-venn-items (rest (math:difference a b)) -5/2)
          (join-lists (place-venn-items (rest shared) 0) (place-venn-items (rest (math:difference b a)) 5/2))))))
    (define write-latex (function (text) (if (= text (format-math a)) (format-latex a) (format-latex b))))
    (replace-picture-text (relabel-picture picture (list (format-math a) (format-math b)) write-latex)
      (join-texts "venn: " (format-math a) " and " (format-math b) " share " (format-math shared)))))

; One column of items around the x axis, each a point with its text as a label.
(define place-venn-items
  (function (items x)
    (define step (if (> (count-items items) 5) (/ 4 (count-items items)) 3/4))
    (define y (* step (/ (- (count-items items) 1) 2)))
    (map-items
      (function (item)
        (define point (list '[] x y))
        (set y (- y step))
        (list 'named (make-symbol (format-math item)) point))
      items)))
