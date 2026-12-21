; voltages(circuit) and currents(circuit): the DC operating point of a circuit of circuits.lisp, as
; numbers. Capacitors are open and inductors are wires; the sources stand at their value at time t.
;
; A linear circuit of exact numbers solves exactly, by rows of fractions, and gives fractions. With
; diodes, transistors, op-amps with rails or switches, or with waves, the kernels solve it in floats:
; Newton's method on G·x + N(x) = B·u (nonlinear_system.rs, one step with C = 0).

; Values this many times smaller than the largest of their list are the leak, and show as 0.
(define operating-point-noise (/ 1 1000000000))

; The source values at time t: exact for numbers, floats otherwise.
(define read-source-values
  (function (netlist t)
    (map-items
      (function (part)
        (define value (get-item-at part 4))
        (if (and (not (is-call-to 'wave value)) (is-number value)) value
            (floats-get (sample-wave value (floats (list t))) 0)))
      (netlist-sources netlist))))

; Is the switch closed at time t: 1 or 0.
(define read-switch-state
  (function (schedule t)
    (floats-get (sample-switch schedule t 1 1) 0)))

(define multiply-rows-by-list
  (function (rows values)
    (map-items (function (row) (fold-items + 0 (combine-items * row values))) rows)))

(define add-rows
  (function (left right)
    (combine-items (function (a b) (combine-items + a b)) left right)))

; The unknowns of the operating point at time t: node voltages, then the own currents. A list.
(define solve-operating-point
  (function (netlist t)
    (define equations (build-node-equations netlist '()))
    (define g (first equations))
    (define size (count-items g))
    (define node-count (- (count-items (netlist-nodes netlist)) 1))
    (define target (multiply-rows-by-list (get-third equations) (read-source-values netlist t)))
    (define switches (netlist-switches netlist))
    (define matrices (build-switch-matrices netlist switches))
    (define index 0)
    (map-items
      (function (part)
        (if (= (read-switch-state (get-item-at part 4) t) 1) (set g (add-rows g (get-item-at matrices index))))
        (set index (+ index 1)))
      switches)
    (define branches (list-netlist-branches netlist))
    (define exact
      (if (and (is-empty branches) (is-empty switches)
               (not (has-item is-approximate target)))
          (solve-exact-operating-point g target node-count)
          nothing))
    (if (not (= exact nothing)) exact
        (do
          (define floats-target (floats (map-items evaluate-to-number target)))
          (define solution
            (if (is-empty branches)
                (solve-linear-system g floats-target)
                (do
                  ; One step of 1 s with C = 0: the inputs at the end of it are the targets as they are.
                  (define identity (map-items (function (row) (map-items (function (column) (if (= row column) 1 0)) (count-to size))) (count-to size)))
                  (define zeros (map-items (function (row) (map-items (function (column) 0) (count-to size))) (count-to size)))
                  (define runs (step-nonlinear-system g zeros identity
                                 (map-items (function (value) (floats (list value value))) (rest (floats-to-list floats-target)))
                                 1 2 1 identity branches))
                  (floats (map-items (function (run) (floats-get run 1)) runs)))))
          (rest (floats-to-list (floats-round solution 9)))))))

; Without the leak to the ground, by rows of fractions. nothing when a node floats, so that the leak
; has to hold it.
(define solve-exact-operating-point
  (function (g target node-count)
    (define size (count-items g))
    (define row-index -1)
    (define rows
      (combine-items
        (function (row value)
          (set row-index (+ row-index 1))
          (define column-index -1)
          (join-lists
            (map-items
              (function (cell)
                (set column-index (+ column-index 1))
                (if (and (= column-index row-index) (< row-index node-count)) (- cell leak-conductance) cell))
              row)
            (list value)))
        g target))
    (if (has-item (function (row) (has-item is-approximate row)) rows) nothing
        (do
          (define reduced (reduce-rows rows size))
          (if (< (count-items reduced) size) nothing
              (map-items (function (row) (get-item-at row size)) reduced))))))

; Rounds to 6 digits, and the leak's traces to 0. Fractions stay as they are.
(define clean-operating-values
  (function (values)
    (define largest (fold-items (function (top value) (pick-larger top (take-absolute-value value))) 0 values))
    (map-items
      (function (value)
        (if (not (is-approximate value)) value
        (if (< (take-absolute-value value) (* largest operating-point-noise)) 0
            (first (rest (floats-to-list (floats-round (floats (list value)) 6)))))))
      values)))

; The current through each part, from its first node to its second. An op-amp: out of its output.
(define list-part-currents
  (function (netlist solution t)
    (define unknowns (list-own-current-unknowns netlist))
    (define read-node (function (node) (if (= node 0) 0 (get-item-at solution (- node 1)))))
    (define sources (netlist-sources netlist))
    (define source-values (read-source-values netlist t))
    (define index -1)
    (define found '())
    (map-items
      (function (part)
        (set index (+ index 1))
        (define kind (first part))
        (define label (get-second part))
        (define across (- (read-node (get-third part)) (read-node (get-item-at part 3))))
        (define own (get-item-at unknowns index))
        (define add (function (name value) (set found (join-lists found (list (list name value))))))
        (if (= kind 'resistor) (add label (/ across (get-item-at part 4))))
        (if (= kind 'capacitor) (add label 0))
        (if (= kind 'switch)
            (add label (/ across (if (= (read-switch-state (get-item-at part 4) t) 1) switch-on-ohms switch-off-ohms))))
        (if (= kind 'current_source)
            (add label (get-item-at source-values (find-position-in sources part))))
        (if (contains-item '(voltage_source inductor current_probe) kind) (add label (get-item-at solution own)))
        (if (= kind 'opamp) (add label (- 0 (get-item-at solution own))))
        (if (= kind 'transformer)
            (do (add (join-texts label " primary") (get-item-at solution own))
                (add (join-texts label " secondary") (get-item-at solution (+ own 1)))))
        (if (is-semiconductor-kind kind) (add label (measure-branch-current part solution))))
      (netlist-parts netlist))
    found))

(define find-position-in
  (function (items item)
    (define position 0)
    (define found nothing)
    (map-items (function (known) (if (and (= found nothing) (= known item)) (set found position)) (set position (+ position 1))) items)
    found))

; The current of a diode or transistor into its first node: its branches that leave or enter it.
(define measure-branch-current
  (function (part solution)
    (define read-unknown (function (unknown) (if (< unknown 0) 0 (evaluate-to-number (get-item-at solution unknown)))))
    (define first-unknown (- (get-third part) 1))
    (fold-items
      (function (total branch)
        (define v (- (read-unknown (get-third branch)) (read-unknown (get-item-at branch 3))))
        (define flow (floats-get (floats-map (get-item-at branch 4) '(v) (floats (list v))) 0))
        (+ total (if (= (first branch) first-unknown) flow 0) (if (= (get-second branch) first-unknown) (- 0 flow) 0)))
      0 (build-part-branches part))))

; (circuit node time) from the arguments: node is a text or nothing, time a number.
(define read-operating-arguments
  (function (name arguments)
    (define count (count-items arguments))
    (if (or (< count 1) (> count 3)) (fail name "expects a circuit, like" (join-texts name "(div)")))
    (define circuit (expect-circuit name (first arguments)))
    (define node nothing)
    (define t 0)
    (map-items
      (function (argument)
        (if (is-text argument) (set node argument)
        (if (or (is-number argument) (and (is-formula argument) (is-empty (list-variables argument))))
            (set t (evaluate-to-number argument))
            (fail name "expects a node like \"out\", or a time, got" (format-math argument)))))
      (rest arguments))
    (list circuit node t)))

(document 'voltages "Circuits" "voltages(circuit, node, t)" "The DC voltages of the nodes, once the circuit has settled: capacitors are open, inductors are wires. Exact fractions for a linear circuit."
  '(("circuit" "made by schematic(...)")
   ("node" "optional: one node, like \"out\". Gives its voltage alone")
   ("t" "optional: the time at which the sources and switches count, 0 by default"))
  "voltages(schematic(voltage_source(\"in\", 0, 9), resistor(\"in\", \"out\", 2e3), resistor(\"out\", 0, 1e3)))")

(define math:voltages
  (function (arguments)
    (define read (read-operating-arguments "voltages" arguments))
    (define netlist (read-circuit-netlist (first read)))
    (define node (get-second read))
    (define names (rest (netlist-nodes netlist)))
    (define values (clean-operating-values (take-items (count-items names) (solve-operating-point netlist (get-third read)))))
    (if (not (= node nothing))
        (do
          (define name (read-node-name "voltages" node))
          (if (= name ground-name) 0
              (do
                (define position (find-position-in names name))
                (if (= position nothing) (fail "voltages: the circuit has no node" name))
                (get-item-at values position))))
        (build-list (combine-items (function (name value) (build-list (list name value))) names values)))))

(document 'currents "Circuits" "currents(circuit, t)" "The DC current through each part, from its first node to its second, once the circuit has settled. An op-amp gives the current out of its output."
  '(("circuit" "made by schematic(...)")
   ("t" "optional: the time at which the sources and switches count, 0 by default"))
  "currents(schematic(voltage_source(\"in\", 0, 9), resistor(\"in\", \"out\", 2e3), resistor(\"out\", 0, 1e3)))")

(define math:currents
  (function (arguments)
    (define read (read-operating-arguments "currents" arguments))
    (if (not (= (get-second read) nothing)) (fail "currents expects a circuit and a time, like currents(div)"))
    (define netlist (read-circuit-netlist (first read)))
    (define t (get-third read))
    (define pairs (list-part-currents netlist (solve-operating-point netlist t) t))
    (define values (clean-operating-values (map-items get-second pairs)))
    (build-list (combine-items (function (pair value) (build-list (list (first pair) value))) pairs values))))
