; General helpers for lists.

(define is-empty (function (items) (= (count-items items) 0)))

(define get-second (function (items) (first (rest items))))

(define get-third (function (items) (first (rest (rest items)))))

; Combines all items into one value, from left to right.
(define fold-items
  (function (combine total items)
    (while (not (is-empty items))
      (set total (combine total (first items)))
      (set items (rest items)))
    total))

(define reverse-items
  (function (items)
    (fold-items (function (reversed item) (prepend item reversed)) '() items)))

(define join-lists
  (function (left right)
    (fold-items (function (joined item) (prepend item joined)) right (reverse-items left))))

(define map-items
  (function (transform items)
    (reverse-items
      (fold-items (function (mapped item) (prepend (transform item) mapped)) '() items))))

(define keep-items
  (function (accept items)
    (reverse-items
      (fold-items (function (kept item) (if (accept item) (prepend item kept) kept)) '() items))))

(define has-item
  (function (accept items)
    (not (is-empty (keep-items accept items)))))

(define contains-item
  (function (items searched)
    (has-item (function (item) (= item searched)) items)))

(define merge-sorted
  (function (comes-before left right)
    (define merged '())
    (while (and (not (is-empty left)) (not (is-empty right)))
      (if (comes-before (first right) (first left))
          (do (set merged (prepend (first right) merged)) (set right (rest right)))
          (do (set merged (prepend (first left) merged)) (set left (rest left)))))
    (join-lists (reverse-items merged) (join-lists left right))))

; Merge sort. Items that tie can change order.
(define sort-items
  (function (comes-before items)
    (if (< (count-items items) 2) items
        (do
          (define halves
            (fold-items
              (function (pair item) (list (get-second pair) (prepend item (first pair))))
              '(() ())
              items))
          (merge-sorted comes-before
            (sort-items comes-before (first halves))
            (sort-items comes-before (get-second halves)))))))
