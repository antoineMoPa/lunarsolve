; transfer(circuit, node): the exact transfer function H(s) of a circuit of lib/circuits.lisp.
;
; The node equations (modified nodal analysis) have entries of degree 1 in s at most: 1/R, s*C,
; and -s*L for the current of an inductor. Their determinants are polynomials, so Cramer's rule
; gives H(s) as a ratio of polynomials. The Bareiss elimination keeps every division exact.
;
; A polynomial is the list of its coefficients, the constant first: 500 + s is (500 1).

(load "circuits.lisp")

(define is-zero-coefficient
  (function (value) (= (math:simplify value) 0)))

; Drops the zeros of the highest degrees. The zero polynomial is ().
(define trim-polynomial
  (function (polynomial)
    (define reversed (reverse-items polynomial))
    (while (and (not (is-empty reversed)) (is-zero-coefficient (first reversed)))
      (set reversed (rest reversed)))
    (reverse-items reversed)))

(define add-polynomials
  (function (left right)
    (define sum '())
    (while (or (not (is-empty left)) (not (is-empty right)))
      (define a (if (is-empty left) 0 (first left)))
      (define b (if (is-empty right) 0 (first right)))
      (set sum (prepend (math:simplify (add a b)) sum))
      (if (not (is-empty left)) (set left (rest left)))
      (if (not (is-empty right)) (set right (rest right))))
    (trim-polynomial (reverse-items sum))))

(define scale-polynomial
  (function (polynomial factor)
    (trim-polynomial (map-items (function (coefficient) (math:simplify (multiply coefficient factor))) polynomial))))

(define negate-polynomial
  (function (polynomial) (scale-polynomial polynomial -1)))

(define multiply-polynomials
  (function (left right)
    (define product '())
    (define shift '())
    (map-items
      (function (coefficient)
        (set product (add-polynomials product (join-lists shift (scale-polynomial right coefficient))))
        (set shift (prepend 0 shift)))
      left)
    product))

(define find-degree
  (function (polynomial) (- (count-items polynomial) 1)))

; (quotient remainder) of a long division.
(define divide-polynomials
  (function (dividend divisor)
    (define quotient '())
    (define remainder (trim-polynomial dividend))
    (define lead (get-item-at divisor (find-degree divisor)))
    (while (and (not (is-empty remainder)) (>= (find-degree remainder) (find-degree divisor)))
      (define shift (- (find-degree remainder) (find-degree divisor)))
      (define factor (math:simplify (divide (get-item-at remainder (find-degree remainder)) lead)))
      (define term (join-lists (map-items (function (index) 0) (count-to shift)) (list factor)))
      (set quotient (add-polynomials quotient term))
      (define next (add-polynomials remainder (negate-polynomial (multiply-polynomials term divisor))))
      ; The highest coefficient cancels. Rounding of formulas may leave it: drop it anyway.
      (if (>= (find-degree next) (find-degree remainder)) (set next (trim-polynomial (take-items (find-degree remainder) next))))
      (set remainder next))
    (list quotient remainder)))

(define find-polynomial-gcd
  (function (left right)
    (while (not (is-empty right))
      (define next (get-second (divide-polynomials left right)))
      (set left right)
      (set right next))
    left))

; The determinant, by Bareiss: each step divides exactly by the pivot of the step before.
(define compute-polynomial-determinant
  (function (rows)
    (define size (count-items rows))
    (define sign 1)
    (define previous (list 1))
    (define step 0)
    (define result nothing)
    (while (and (< step size) (= result nothing))
      ; A row with a pivot that is not 0 comes up to this step.
      (define found (keep-items (function (row) (not (is-empty (get-item-at row step)))) (drop-items step rows)))
      (if (is-empty found)
          (set result '())
          (do
            (define pivot-row (first found))
            (define before (take-items step rows))
            (define after (drop-items step rows))
            (if (not (= (first after) pivot-row))
                (do (set sign (- 0 sign))
                    (set after (prepend pivot-row (remove-first-match after pivot-row (first after))))))
            (define pivot (get-item-at pivot-row step))
            (define reduced
              (map-items
                (function (row)
                  (define head (get-item-at row step))
                  (map-items
                    (function (column)
                      (if (<= column step) (get-item-at row column)
                          (first (divide-polynomials
                            (add-polynomials (multiply-polynomials (get-item-at row column) pivot)
                                             (negate-polynomial (multiply-polynomials head (get-item-at pivot-row column))))
                            previous))))
                    (count-to size)))
                (rest after)))
            (set rows (join-lists before (prepend pivot-row reduced)))
            (set previous pivot)
            (set step (+ step 1)))))
    (if (= result nothing) (scale-polynomial previous sign) result)))

; Takes out the row pivot, and puts the row it replaces where pivot was.
(define remove-first-match
  (function (rows pivot replacement)
    (define done false)
    (map-items
      (function (row) (if (and (not done) (= row pivot)) (do (set done true) replacement) row))
      (rest rows))))

(define replace-column
  (function (rows column values)
    (combine-items
      (function (row value)
        (map-items (function (index) (if (= index column) value (get-item-at row index))) (count-to (count-items row))))
      rows values)))

; The node equations as polynomial rows: (rows target nodes), driven by one source of value 1.
(define build-polynomial-equations
  (function (circuit driver)
    (define parts (circuit-parts circuit))
    (define nodes (list-circuit-nodes circuit))
    (define node-count (count-items nodes))
    (define size (fold-items (function (total part) (+ total (count-own-currents (get-second part)))) node-count parts))
    (define entries '())
    (define add-entry
      (function (row column polynomial)
        (if (and (not (= row nothing)) (not (= column nothing)))
            (set entries (prepend (list row column polynomial) entries)))))
    (define targets '())
    (define add-target
      (function (row amount)
        (if (not (= row nothing)) (set targets (prepend (list row amount) targets)))))
    (define branch-index node-count)
    (map-items
      (function (part)
        (define kind (get-second part))
        (define plus (find-node-position nodes (get-third part)))
        (define minus (find-node-position nodes (get-item-at part 3)))
        (define value (get-item-at part 4))
        (define stamp-admittance
          (function (polynomial)
            (add-entry plus plus polynomial)
            (add-entry minus minus polynomial)
            (add-entry plus minus (negate-polynomial polynomial))
            (add-entry minus plus (negate-polynomial polynomial))))
        (define stamp-own-current
          (function (branch from to)
            (add-entry from branch (list 1))
            (add-entry to branch (list -1))
            (add-entry branch from (list 1))
            (add-entry branch to (list -1))))
        (define find-extra-node (function (index) (find-node-position nodes (get-item-at part (+ 5 index)))))
        (if (= kind 'resistor) (stamp-admittance (list (math:simplify (divide 1 value))))
        (if (= kind 'capacitor) (stamp-admittance (list 0 value))
        (if (= kind 'current_source)
            (if (= part driver) (do (add-target plus 1) (add-target minus -1)))
        ; An op-amp, ideal: its own current goes into the output, and its row holds plus = minus.
        (if (= kind 'opamp)
            (do
              (add-entry (find-extra-node 0) branch-index (list 1))
              (add-entry branch-index plus (list 1))
              (add-entry branch-index minus (list -1))
              (set branch-index (+ branch-index 1)))
        (if (= kind 'transformer)
            (do
              (define second (+ branch-index 1))
              (define inductances (find-transformer-inductances value))
              (stamp-own-current branch-index plus minus)
              (stamp-own-current second (find-extra-node 0) (find-extra-node 1))
              (add-entry branch-index branch-index (list 0 (multiply -1 (first inductances))))
              (add-entry second second (list 0 (multiply -1 (get-second inductances))))
              (add-entry branch-index second (list 0 (multiply -1 (get-third inductances))))
              (add-entry second branch-index (list 0 (multiply -1 (get-third inductances))))
              (set branch-index (+ branch-index 2)))
            (do
              (add-entry plus branch-index (list 1))
              (add-entry minus branch-index (list -1))
              (add-entry branch-index plus (list 1))
              (add-entry branch-index minus (list -1))
              (if (= kind 'inductor) (add-entry branch-index branch-index (list 0 (multiply -1 value))))
              (if (= part driver) (add-target branch-index 1))
              (set branch-index (+ branch-index 1)))))))))
      parts)
    (define sum-entries
      (function (items row column)
        (fold-items
          (function (total entry)
            (if (and (= (first entry) row) (= (get-second entry) column)) (add-polynomials total (get-third entry)) total))
          '() items)))
    (list
      (map-items (function (row) (map-items (function (column) (sum-entries entries row column)) (count-to size)))
                 (count-to size))
      (map-items
        (function (row)
          (fold-items (function (total entry) (if (= (first entry) row) (add total (get-second entry)) total)) 0 targets))
        (count-to size))
      nodes)))

; Coefficients to c0 + c1*s + ...
(define build-polynomial-formula
  (function (polynomial)
    (define s (make-symbol "s"))
    (define total 0)
    (define power 0)
    (map-items
      (function (coefficient)
        (set total (add total (multiply coefficient (raise s power))))
        (set power (+ power 1)))
      polynomial)
    (math:simplify total)))

(document 'transfer "Circuits" "transfer(circuit, node, reference)" "The exact transfer function H(s): the voltage at node for 1 volt from the first source. H(i*2*pi*f) is the response at f Hz. Op-amps count as ideal."
  '(("circuit" "made by schematic(...)")
   ("node" "the output node")
   ("reference" "optional: the output is node minus reference"))
  "transfer(schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 1e-6)), \"out\")")

(define math:transfer
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 2) (> count 3)) (fail "transfer expects a circuit and a node, like transfer(rc, \"out\")"))
    (define circuit (expect-circuit "transfer" (first arguments)))
    (if (has-item (function (part) (is-semiconductor-kind (get-second part))) (circuit-parts circuit))
        (fail "transfer works on linear circuits: diodes and transistors have no H(s). Use scope or simulate"))
    (if (has-item (function (part) (= (get-second part) 'switch)) (circuit-parts circuit))
        (fail "transfer works on circuits that stay the same: a switch changes it. Use scope or simulate"))
    (define output (read-node-name "transfer" (get-second arguments)))
    (define reference (if (= count 3) (read-node-name "transfer" (get-third arguments)) ground-name))
    (define nodes (list-circuit-nodes circuit))
    (map-items
      (function (node)
        (if (and (not (= node ground-name)) (not (contains-item nodes node)))
            (fail "transfer: the circuit has no node" node)))
      (list output reference))
    (define equations (build-polynomial-equations circuit (find-driving-source circuit)))
    (define rows (first equations))
    (if (> (count-items rows) 12) (fail "transfer works on circuits of up to 12 equations"))
    (define target (map-items (function (amount) (if (= amount 0) '() (list amount))) (get-second equations)))
    (define denominator (compute-polynomial-determinant rows))
    (if (is-empty denominator) (fail "transfer: the circuit has no single solution"))
    (define read-numerator
      (function (node)
        (define position (find-node-position nodes node))
        (if (= position nothing) '() (compute-polynomial-determinant (replace-column rows position target)))))
    (define numerator (add-polynomials (read-numerator output) (negate-polynomial (read-numerator reference))))
    (if (is-empty numerator) 0
        (do
          (define common (find-polynomial-gcd denominator numerator))
          (set numerator (first (divide-polynomials numerator common)))
          (set denominator (first (divide-polynomials denominator common)))
          ; The highest power of s in the denominator gets 1 in front.
          (define lead (get-item-at denominator (find-degree denominator)))
          (divide (build-polynomial-formula (scale-polynomial numerator (divide 1 lead)))
                  (build-polynomial-formula (scale-polynomial denominator (divide 1 lead))))))))

(define find-driving-source
  (function (circuit)
    (define sources (keep-items (function (part) (= (get-second part) 'voltage_source)) (circuit-parts circuit)))
    (if (is-empty sources)
        (set sources (keep-items (function (part) (= (get-second part) 'current_source)) (circuit-parts circuit))))
    (if (is-empty sources) (fail "transfer needs a source in the circuit"))
    (first sources)))
