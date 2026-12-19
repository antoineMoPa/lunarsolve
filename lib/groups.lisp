; Permutations and finite groups. A permutation is the list of its images: [2, 3, 1] sends 1 to 2,
; 2 to 3 and 3 to 1. A group is the list of its permutations, the identity first.

(load "matrices.lisp")
(load "combinatorics.lisp")

(define maximum-group-order 5040)
(define maximum-table-order 60)

; ---- Permutations ----

(define expect-permutation
  (function (name value)
    (if (not (is-math-list value)) (fail name "needs a permutation like [2, 3, 1], got" (format-math value)))
    (define images (rest value))
    (define valid
      (and (not (has-item (function (image) (not (is-integer image))) images))
           (= (sort-items (function (a b) (< a b)) images)
              (map-items (function (index) (+ index 1)) (count-to (count-items images))))))
    (if (not valid)
        (fail name (join-texts "needs each number from 1 to " (format-value (count-items images))
                               " once, like [2, 3, 1], got " (format-math value))))
    images))

; Applies right first, then left.
(define compose-images
  (function (left right)
    (map-items (function (image) (get-item-at left (- image 1))) right)))

(define list-cycles
  (function (images)
    (define seen '())
    (define cycles '())
    (map-items
      (function (index)
        (define start (+ index 1))
        (if (not (contains-item seen start))
            (do
              (define cycle (list start))
              (define next (get-item-at images index))
              (while (not (= next start))
                (set cycle (prepend next cycle))
                (set next (get-item-at images (- next 1))))
              (set seen (join-lists cycle seen))
              (set cycles (prepend (reverse-items cycle) cycles)))))
      (count-to (count-items images)))
    (reverse-items cycles)))

(document 'compose_permutations "Groups" "compose_permutations(p, q)" "The permutation that applies q first, then p."
  '(("p" "a permutation, as the list of its images")
   ("q" "a permutation of the same size"))
  "compose_permutations([2, 1, 3], [1, 3, 2])")

(define math:compose_permutations
  (function (p q)
    (define left (expect-permutation "compose_permutations" p))
    (define right (expect-permutation "compose_permutations" q))
    (if (not (= (count-items left) (count-items right)))
        (fail "compose_permutations needs two permutations of the same size"))
    (build-list (compose-images left right))))

(document 'invert_permutation "Groups" "invert_permutation(p)" "The permutation that undoes p."
  '(("p" "a permutation, as the list of its images"))
  "invert_permutation([2, 3, 1])")

(define math:invert_permutation
  (function (p)
    (define position 0)
    (build-list
      (map-items get-second
        (sort-items (function (a b) (< (first a) (first b)))
          (map-items (function (image) (set position (+ position 1)) (list image position))
                     (expect-permutation "invert_permutation" p)))))))

(document 'cycles "Groups" "cycles(p)" "The cycles of a permutation: [1, 2] means 1 goes to 2 and 2 to 1. Numbers that stay are left out."
  '(("p" "a permutation, as the list of its images"))
  "cycles([2, 1, 4, 5, 3])")

(define math:cycles
  (function (p)
    (build-matrix
      (keep-items (function (cycle) (> (count-items cycle) 1)) (list-cycles (expect-permutation "cycles" p))))))

(document 'permutation_order "Groups" "permutation_order(p)" "How many times to apply p to get back to the start."
  '(("p" "a permutation, as the list of its images"))
  "permutation_order([2, 1, 4, 5, 3])")

(define math:permutation_order
  (function (p)
    (fold-items (function (total cycle) (discrete-math 'lcm total (count-items cycle)))
                1 (list-cycles (expect-permutation "permutation_order" p)))))

(document 'permutation_sign "Groups" "permutation_sign(p)" "1 when p is an even number of swaps, -1 when it is odd."
  '(("p" "a permutation, as the list of its images"))
  "permutation_sign([2, 1, 3])")

(define math:permutation_sign
  (function (p)
    (fold-items (function (sign cycle) (if (= (mod-two (count-items cycle)) 0) (- sign) sign))
                1 (list-cycles (expect-permutation "permutation_sign" p)))))

; ---- Groups ----

; A number that tells permutations apart: their images as digits.
(define pack-images
  (function (images)
    (define base (+ 1 (count-items images)))
    (fold-items (function (total image) (+ (* total base) image)) 0 images)))

; Sorted keys in a search tree: () or (key left right).
(define has-key
  (function (tree key)
    (while (not (is-empty tree))
      (define top (first tree))
      (if (= top key) (return true))
      (set tree (if (< key top) (get-second tree) (get-third tree))))
    false))

(define insert-key
  (function (tree key)
    (if (is-empty tree) (list key '() '())
    (if (< key (first tree))
        (list (first tree) (insert-key (get-second tree) key) (get-third tree))
        (list (first tree) (get-second tree) (insert-key (get-third tree) key))))))

; Starts from the identity, and multiplies by each generator until nothing new comes.
(define generate-group-elements
  (function (name generators)
    (define identity (map-items (function (index) (+ index 1)) (count-to (count-items (first generators)))))
    (define seen (insert-key '() (pack-images identity)))
    (define found (list identity))
    (define count 1)
    (define newest (list identity))
    (while (not (is-empty newest))
      (define next '())
      (map-items
        (function (element)
          (map-items
            (function (generator)
              (define product (compose-images generator element))
              (define key (pack-images product))
              (if (not (has-key seen key))
                  (do
                    (set seen (insert-key seen key))
                    (set count (+ count 1))
                    (if (> count maximum-group-order)
                        (fail name (join-texts "stops at " (format-value maximum-group-order) " elements, and this group has more")))
                    (set next (prepend product next)))))
            generators))
        newest)
      (set newest (reverse-items next))
      (set found (join-lists next found)))
    (reverse-items found)))

(document 'generate_group "Groups" "generate_group(permutations)" "Every permutation that products of these ones make. length(group) is the order of the group."
  '(("permutations" "a list of permutations of the same size"))
  "generate_group([[2, 3, 1]])")

(define math:generate_group
  (function (permutations)
    (define generators
      (map-items (function (p) (expect-permutation "generate_group" p)) (get-list-items permutations)))
    (if (is-empty generators) (fail "generate_group needs at least 1 permutation"))
    (if (has-item (function (p) (not (= (count-items p) (count-items (first generators))))) generators)
        (fail "generate_group needs permutations of the same size"))
    (build-matrix (generate-group-elements "generate_group" generators))))

(define expect-group-size
  (function (name n smallest largest)
    (if (not (and (is-integer n) (>= n smallest) (<= n largest)))
        (fail name (join-texts "expects a whole number from " (format-value smallest) " to " (format-value largest) ", got " (format-math n))))
    n))

; 1 -> 2 -> ... -> n -> 1
(define build-rotation
  (function (n) (join-lists (map-items (function (index) (+ index 2)) (count-to (- n 1))) '(1))))

(document 'cyclic_group "Groups" "cyclic_group(n)" "The rotations of a polygon with n corners: n elements."
  '(("n" "a whole number from 1 to 200"))
  "cyclic_group(3)")

(define math:cyclic_group
  (function (n)
    (expect-group-size "cyclic_group" n 1 200)
    (build-matrix (generate-group-elements "cyclic_group" (list (build-rotation n))))))

(document 'dihedral_group "Groups" "dihedral_group(n)" "The rotations and reflections of a polygon with n corners: 2n elements."
  '(("n" "a whole number from 3 to 100"))
  "length(dihedral_group(4))")

(define math:dihedral_group
  (function (n)
    (expect-group-size "dihedral_group" n 3 100)
    (build-matrix
      (generate-group-elements "dihedral_group"
        (list (build-rotation n) (map-items (function (index) (- n index)) (count-to n)))))))

(document 'symmetric_group "Groups" "symmetric_group(n)" "Every permutation of n items: n! elements."
  '(("n" "a whole number from 1 to 7"))
  "length(symmetric_group(4))")

(define math:symmetric_group
  (function (n)
    (expect-group-size "symmetric_group" n 1 7)
    (define numbers (map-items (function (index) (+ index 1)) (count-to n)))
    (build-matrix (list-arrangements numbers n))))

; ---- Tables ----

(define expect-group-elements
  (function (name group)
    (define elements (map-items (function (p) (expect-permutation name p)) (get-list-items group)))
    (if (is-empty elements) (fail name "needs a group, like cyclic_group(4)"))
    (if (> (count-items elements) maximum-table-order)
        (fail name (join-texts "works on groups of up to " (format-value maximum-table-order) " elements")))
    (if (has-item (function (p) (not (= (count-items p) (count-items (first elements))))) elements)
        (fail name "needs permutations of the same size"))
    elements))

; Rows of positions: row a, column b holds the position of a after b.
(define list-table-rows
  (function (name elements)
    (define keys (map-items pack-images elements))
    (define find-position
      (function (key)
        (define position 1)
        (define left keys)
        (while (and (not (is-empty left)) (not (= (first left) key)))
          (set position (+ position 1))
          (set left (rest left)))
        (if (is-empty left) (fail name "needs a whole group: a product of two elements is missing. Try generate_group"))
        position))
    (map-items
      (function (a)
        (map-items (function (b) (find-position (pack-images (compose-images a b)))) elements))
      elements)))

(document 'cayley_table "Groups" "cayley_table(group)" "The multiplication table of a group. Row a, column b holds the position of a*b (b first, then a) in the list."
  '(("group" "a list of up to 60 permutations, like dihedral_group(3)"))
  "cayley_table(cyclic_group(4))")

(define math:cayley_table
  (function (group)
    (build-matrix (list-table-rows "cayley_table" (expect-group-elements "cayley_table" group)))))

(document 'is_abelian "Groups" "is_abelian(permutations)" "True when the order of a product never matters. It is enough to give the generators of a group."
  '(("permutations" "a group of up to 60 permutations, or its generators"))
  "is_abelian(dihedral_group(3))")

(define math:is_abelian
  (function (permutations)
    (define elements (expect-group-elements "is_abelian" permutations))
    (not (has-item
      (function (a) (has-item (function (b) (not (= (compose-images a b) (compose-images b a)))) elements))
      elements))))
