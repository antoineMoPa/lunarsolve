; Lists of numbers and formulas: sums, running sums, sorting, statistics and evenly spaced lists.
; Everything stays exact: mean([1, 2]) is 3/2 and linspace(0, 1, 4) is [0, 1/3, 2/3, 1].

; sum(1, 2, 3) and sum([1, 2, 3]) both mean the items 1, 2, 3.
(define list-variadic-items
  (function (name arguments)
    (define values
      (if (and (= (count-items arguments) 1) (or (is-call-to '[] (first arguments)) (is-call-to 'set (first arguments))))
          (get-list-items (first arguments))
          arguments))
    (if (is-empty values) (fail name "needs at least 1 item"))
    values))

; True when left comes before right. Fails when the order depends on an unknown.
; sqrt(2) and 7/5 compare by their decimals once the exact difference is not a plain number.
(define is-item-before
  (function (name left right)
    (define below (is-below (expect-formula left) (expect-formula right)))
    (if (or (= below true) (= below false)) below
        (do
          (define difference (approximate-formula (subtract left right) 30))
          (if (is-number difference) (< difference 0)
              (fail name "needs real numbers, cannot order" (format-math left) "and" (format-math right)))))))

(define sort-math-items
  (function (name items)
    (sort-items (function (left right) (is-item-before name left right)) items)))

; Library names stay free for programs: sum = 0 makes sum a variable, like total = 0.

; ---- Sums ----

(document 'sum "Lists" "sum(list)" "The sum of the items. Also sum(a, b, ...), and sum(k^2, k, 1, n) for k from 1 to n, where n can be an unknown or infinity."
  '(("list" "a list of numbers, formulas or vectors"))
  "sum([1, 2, 3, 4])")

(define math:sum
  (function (arguments)
    (if (has-sum-bounds arguments) (return (sum-between arguments)))
    (define values (list-variadic-items "sum" arguments))
    (fold-items add (first values) (rest values))))

(document 'product "Lists" "product(list)" "The product of the items. Also product(a, b, ...), and product(k, k, 1, 5) for k from 1 to 5."
  '(("list" "a list of numbers or formulas"))
  "product([1, 2, 3, 4])")

(define math:product
  (function (arguments)
    (if (has-sum-bounds arguments) (return (multiply-between arguments)))
    (define values (list-variadic-items "product" arguments))
    (fold-items multiply (first values) (rest values))))

(document 'cumsum "Lists" "cumsum(list)" "The running sums: item k is the sum of the first k items."
  '(("list" "a list of numbers or formulas"))
  "cumsum([1, 2, 3, 4])")

(define math:cumsum
  (function (items)
    (define total 0)
    (build-list
      (map-items (function (item) (do (set total (add total item)) total))
                 (get-list-items items)))))

(document 'differences "Lists" "differences(list)" "The differences of neighbors: item k is list[k + 1] - list[k]. Undoes cumsum, apart from the first item."
  '(("list" "a list of numbers or formulas"))
  "differences([1, 4, 9, 16])")

(define math:differences
  (function (items)
    (define values (get-list-items items))
    (define result '())
    (while (> (count-items values) 1)
      (set result (prepend (subtract (get-second values) (first values)) result))
      (set values (rest values)))
    (build-list (reverse-items result))))

; ---- Statistics ----

(document 'mean "Lists" "mean(list)" "The average of the items. Also mean(a, b, ...)."
  '(("list" "a list of numbers or formulas"))
  "mean([1, 2, 3, 4])")

(define math:mean
  (function (arguments)
    (define values (list-variadic-items "mean" arguments))
    (divide (fold-items add (first values) (rest values)) (count-items values))))

(document 'median "Lists" "median(list)" "The middle item once sorted, or the mean of the two middle items."
  '(("list" "a list of real numbers"))
  "median([5, 1, 4, 2])")

(define math:median
  (function (items)
    (define sorted (build-list (sort-math-items "median" (list-variadic-items "median" (list items)))))
    (define size (count-items (get-list-items sorted)))
    (define half (discrete-math 'quotient size 2))
    (if (= (- size (* 2 half)) 1)
        (get-list-item sorted (+ half 1))
        (divide (add (get-list-item sorted half) (get-list-item sorted (+ half 1))) 2))))

(document 'min "Lists" "min(list)" "The smallest item. Also min(a, b, ...)."
  '(("list" "a list of real numbers"))
  "min([3, -1, 2])")

(define math:min
  (function (arguments)
    (define values (list-variadic-items "min" arguments))
    (fold-items (function (best item) (if (is-item-before "min" item best) item best))
                (first values) (rest values))))

(document 'max "Lists" "max(list)" "The largest item. Also max(a, b, ...)."
  '(("list" "a list of real numbers"))
  "max([3, -1, 2])")

(define math:max
  (function (arguments)
    (define values (list-variadic-items "max" arguments))
    (fold-items (function (best item) (if (is-item-before "max" best item) item best))
                (first values) (rest values))))

; ---- Order ----

(document 'sort "Lists" "sort(list)" "The items from smallest to largest."
  '(("list" "a list of real numbers"))
  "sort([3, 1/2, -1, 2])")

(define math:sort
  (function (items) (build-list (sort-math-items "sort" (get-list-items items)))))

(document 'reverse "Lists" "reverse(list)" "The items in the opposite order."
  '(("list" "a list"))
  "reverse([1, 2, 3])")

(define math:reverse
  (function (items) (build-list (reverse-items (get-list-items items)))))

; ---- Evenly spaced lists ----

(document 'linspace "Lists" "linspace(first, last, count)" "count numbers evenly spaced from first to last, both included."
  '(("first" "the first number")
   ("last" "the last number")
   ("count" "how many numbers, at least 2"))
  "linspace(0, 1, 5)")

(define math:linspace
  (function (start stop count)
    (if (or (not (is-integer count)) (< count 2))
        (fail "linspace needs a count of 2 or more, got" (format-math count)))
    (define step (divide (subtract stop start) (- count 1)))
    (define result '())
    (define k (- count 1))
    (while (>= k 0)
      (set result (prepend (add start (multiply k step)) result))
      (set k (- k 1)))
    (build-list result)))

(document 'range "Lists" "range(first, last, step)" "The numbers first, first + step, ... up to last. first..last is the short form with a step of 1."
  '(("first" "the first number")
   ("last" "the bound, included when reached")
   ("step" "optional, 1 by default. Negative to count down"))
  "range(1, 10, 3)")

; first..last
(define build-range
  (function (start stop)
    (build-stepped-range (check-loop-bound start) (check-loop-bound stop) 1)))

(define build-stepped-range
  (function (start stop step)
    (define result '())
    (define value start)
    (while (if (> step 0) (<= value stop) (>= value stop))
      (set result (prepend value result))
      (set value (+ value step)))
    (build-list (reverse-items result))))

(define math:range
  (function (arguments)
    (define size (count-items arguments))
    (if (not (or (= size 2) (= size 3)))
        (fail "write range(first, last) or range(first, last, step), like range(1, 10, 2)"))
    (define start (first arguments))
    (define stop (get-second arguments))
    (define step (if (= size 3) (get-third arguments) 1))
    (if (not (and (is-number start) (is-number stop) (is-number step)))
        (fail "range needs numbers, like range(1, 10, 2)"))
    (if (= step 0) (fail "range needs a step that is not 0"))
    (build-stepped-range start stop step)))
