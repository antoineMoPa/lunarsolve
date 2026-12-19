; The numbers of a circuit of circuits.lisp: its node equations, and runs of them in time.
;
; Modified nodal analysis: one unknown per node (its voltage, the ground has none) and one per
; voltage source or inductor (its current). The equations are G·x + C·x' = B·u(t):
;   - G: 1/R between nodes, and the ±1 that tie a branch current to its two nodes
;   - C: the capacitances, and -L on the current of each inductor
;   - B: where each source pushes: its current into the nodes, or its voltage on its branch
; O picks the probes: O·x is the voltage of each probe. crates/kernels/src/linear_system.rs
; solves the equations; it knows nothing of circuits. With diodes or transistors, their currents
; come as branches (semiconductors.lisp): nonlinear_system.rs steps the equations, and
; steady_state.lisp finds where they settle.
;
; A netlist is (netlist nodes parts probes):
;   nodes   texts, the ground first: a node is its position in this list
;   parts   (kind label plus minus amount): amount is a number, or the wave of a source.
;           Transistors have their base or gate after it; the amount of a MOSFET is two numbers
;   probes  (label plus minus)

; A conductance from each node to the ground, so a node with only capacitors has a voltage.
(define leak-conductance (/ 1 1000000000000))
(define maximum-circuit-nodes 60)
(define screen-points 2001)
; Steps per screen point, at most: 400000 steps over the screen.
(define maximum-substeps 199)
(define maximum-period-samples 65536)
; With diodes or transistors each sample costs far more.
(define maximum-nonlinear-period-samples 16384)
; The longest common period, in shortest periods of the sources, that steady state accepts.
(define maximum-period-ratio 4096)

(define part-label-letters
  '((resistor "R") (capacitor "C") (inductor "L") (voltage_source "V") (current_source "I")
    (diode "D") (led "D") (zener "D") (npn "Q") (pnp "Q") (nmos "M") (pmos "M")))

(define find-table-entry
  (function (table key)
    (get-second (first (keep-items (function (entry) (= (first entry) key)) table)))))

(define is-source-kind
  (function (kind) (or (= kind 'voltage_source) (= kind 'current_source))))

; Voltage sources and inductors carry a current of their own among the unknowns.
(define has-own-current
  (function (kind) (or (= kind 'voltage_source) (= kind 'inductor))))

(define netlist-nodes (function (netlist) (get-second netlist)))
(define netlist-parts (function (netlist) (get-third netlist)))
(define netlist-probes (function (netlist) (get-item-at netlist 3)))
(define netlist-sources
  (function (netlist) (keep-items (function (part) (is-source-kind (first part))) (netlist-parts netlist))))

; A formula of numbers, like 1/(2*pi*50), as a decimal of 17 digits.
(define evaluate-to-number
  (function (value) (if (is-number value) value (approximate-formula value 17))))

(define pick-smaller (function (a b) (if (< a b) a b)))
(define pick-larger (function (a b) (if (> a b) a b)))
(define take-absolute-value (function (number) (if (< number 0) (- 0 number) number)))
(define round-to-integer (function (number) (floor (+ number (/ 1 2)))))

; Waves print rounded to a millionth, so their lists stay short.
(define convert-wave-to-list
  (function (values) (floats-to-list (floats-map '(* 1/1000000 (floor (+ (* x 1000000) 1/2))) 'x values))))

; ([] 1 2 sqrt(2)) -> (floats 1 2 1.414...). Formulas of numbers are computed first.
(define convert-values-to-floats
  (function (values)
    (if (has-item (function (value) (not (is-number value))) (rest values))
        (floats (map-items evaluate-to-number (rest values)))
        (floats values))))

; (schematic (part kind plus minus value) ... (probe plus minus label) ...) -> a netlist.
; Labels count each letter: R1, R2, C1...
(define read-circuit-netlist
  (function (circuit)
    (define nodes (list ground-name))
    (define find-node
      (function (name)
        (define position (find-node-position nodes name))
        (if (= position nothing)
            (do (set nodes (join-lists nodes (list name))) (- (count-items nodes) 1))
            position)))
    (define counts '())
    (define label-part
      (function (kind)
        (define letter (find-table-entry part-label-letters kind))
        (define count (+ 1 (count-items (keep-items (function (known) (= known letter)) counts))))
        (set counts (prepend letter counts))
        (join-texts letter (format-value count))))
    (define parts '())
    (define probes '())
    (map-items
      (function (item)
        (if (is-call-to 'part item)
            (do
              (define kind (get-second item))
              (define label (label-part kind))
              (define plus (find-node (get-third item)))
              (define minus (find-node (get-item-at item 3)))
              (define value (get-item-at item 4))
              (define amount
                (if (is-source-kind kind) value
                (if (or (= kind 'nmos) (= kind 'pmos)) (map-items evaluate-to-number value)
                    (evaluate-to-number value))))
              (define control (if (> (count-items item) 5) (list (find-node (get-item-at item 5))) '()))
              (set parts (prepend (join-lists (list kind label plus minus amount) control) parts)))
            (do
              (define plus (find-node (get-second item)))
              (define minus (find-node (get-third item)))
              (set probes (prepend (list (get-item-at item 3) plus minus) probes)))))
      (rest circuit))
    (list 'netlist nodes (reverse-items parts) (reverse-items probes))))

; The nodes a part of a netlist touches.
(define list-part-nodes
  (function (part)
    (join-lists (list (get-third part) (get-item-at part 3))
                (if (> (count-items part) 5) (list (get-item-at part 5)) '()))))

; The mistakes schematic(...) reports at once.
(define check-circuit-netlist
  (function (netlist)
    (if (> (count-items (netlist-nodes netlist)) maximum-circuit-nodes)
        (fail "a circuit has up to" (format-value maximum-circuit-nodes) "nodes"))
    (map-items
      (function (probe)
        (if (not (has-item (function (part) (contains-item (list-part-nodes part) (get-second probe))) (netlist-parts netlist)))
            (fail (join-texts "probe " (first probe) ": no part touches the node "
                              (get-item-at (netlist-nodes netlist) (get-second probe))))))
      (netlist-probes netlist))
    netlist))

; The probes, or every named node when there are none. Up to 4: a scope has 4 channels.
(define list-scope-probes
  (function (netlist)
    (if (not (is-empty (netlist-probes netlist)))
        (take-items 4 (netlist-probes netlist))
        (map-items
          (function (node) (list (get-item-at (netlist-nodes netlist) node) node 0))
          (take-items 4 (rest (count-to (count-items (netlist-nodes netlist)))))))))

; Rows of numbers from (row column amount) entries; entries on the same cell add up.
(define build-dense-rows
  (function (row-count column-count entries)
    (map-items
      (function (row)
        (define in-row (keep-items (function (entry) (= (first entry) row)) entries))
        (map-items
          (function (column)
            (fold-items (function (total entry) (if (= (get-second entry) column) (+ total (get-third entry)) total))
                        0 in-row))
          (count-to column-count)))
      (count-to row-count))))

; (G C B O): the node equations of a netlist, and O for the probes.
(define build-node-equations
  (function (netlist probes)
    (define node-count (- (count-items (netlist-nodes netlist)) 1))
    (define parts (netlist-parts netlist))
    (define size (+ node-count (count-items (keep-items (function (part) (has-own-current (first part))) parts))))
    ; Node n is the unknown n - 1. The ground is no unknown.
    (define find-unknown (function (node) (if (= node 0) nothing (- node 1))))
    (define g-entries '())
    (define c-entries '())
    (define b-entries '())
    (define add-entry
      (function (entries row column amount)
        (if (or (= row nothing) (= column nothing)) entries (prepend (list row column amount) entries))))
    (define stamp-between
      (function (entries plus minus amount)
        (set entries (add-entry entries plus plus amount))
        (set entries (add-entry entries minus minus amount))
        (set entries (add-entry entries plus minus (- 0 amount)))
        (add-entry entries minus plus (- 0 amount))))
    (map-items (function (node) (set g-entries (add-entry g-entries node node leak-conductance))) (count-to node-count))
    (define branch node-count)
    (define source-index 0)
    (map-items
      (function (part)
        (define kind (first part))
        (define plus (find-unknown (get-third part)))
        (define minus (find-unknown (get-item-at part 3)))
        (define amount (get-item-at part 4))
        (if (= kind 'resistor) (set g-entries (stamp-between g-entries plus minus (/ 1 amount))))
        (if (= kind 'capacitor) (set c-entries (stamp-between c-entries plus minus amount)))
        (if (= kind 'current_source)
            (do (set b-entries (add-entry b-entries plus source-index 1))
                (set b-entries (add-entry b-entries minus source-index -1))))
        (if (has-own-current kind)
            (do
              (set g-entries (add-entry g-entries plus branch 1))
              (set g-entries (add-entry g-entries minus branch -1))
              (set g-entries (add-entry g-entries branch plus 1))
              (set g-entries (add-entry g-entries branch minus -1))
              (if (= kind 'inductor) (set c-entries (add-entry c-entries branch branch (- 0 amount))))
              (if (= kind 'voltage_source) (set b-entries (add-entry b-entries branch source-index 1)))
              (set branch (+ branch 1))))
        (if (is-source-kind kind) (set source-index (+ source-index 1))))
      parts)
    (define o-entries '())
    (define probe-index 0)
    (map-items
      (function (probe)
        (set o-entries (add-entry o-entries probe-index (find-unknown (get-second probe)) 1))
        (set o-entries (add-entry o-entries probe-index (find-unknown (get-third probe)) -1))
        (set probe-index (+ probe-index 1)))
      probes)
    (list (build-dense-rows size size g-entries)
          (build-dense-rows size size c-entries)
          (build-dense-rows size source-index b-entries)
          (build-dense-rows probe-index size o-entries))))

; ---- Waves ----

; The value of a wave at t, as a formula for floats-map. A number or a formula of t stays as is.
(define build-wave-formula
  (function (wave)
    (if (not (is-call-to 'wave wave)) wave
        (do
          (define kind (get-second wave))
          (define amplitude (get-third wave))
          (define frequency (if (= kind 'formula) nothing (get-item-at wave 3)))
          ; The position in the period: t*f - floor(t*f), from 0 to 1.
          (define build-position
            (function (shift)
              (define turns (list '+ (list '* frequency 't) shift))
              (list '+ turns (list '* -1 (list 'floor turns)))))
          (if (= kind 'sine) (list '* amplitude (list 'sin (list '+ (list '* 2 'π frequency 't) (get-item-at wave 4))))
          ; High while the position is below the duty: -floor(position - duty) is 1, then 0.
          (if (= kind 'square) (list '* -1 amplitude (list 'floor (list '+ (build-position 0) (list '* -1 (get-item-at wave 4)))))
          (if (= kind 'triangle)
              (list '* amplitude (list '+ 1 (list '* -4 (list 'abs (list '+ (build-position (/ 1 4)) (/ -1 2))))))
          (if (= kind 'formula) (get-third wave)
              (fail "unknown wave" (format-math wave))))))))))

; The wave at each time: floats.
(define sample-wave
  (function (wave times)
    (if (is-call-to 'wave wave)
        (if (= (get-second wave) 'samples)
            ; (wave samples rate signal): linear between samples, then it starts over.
            (floats-interpolate (convert-values-to-floats (get-item-at wave 3))
                                (floats-multiply times (evaluate-to-number (get-third wave))))
            (floats-map (build-wave-formula wave) '(t) times))
        (floats-map wave '(t) times))))

; (exact seconds): the repeat time of a wave, exact when its numbers are. nothing for a constant
; or a formula of t.
(define find-wave-period
  (function (wave)
    (if (not (is-call-to 'wave wave)) nothing
        (do
          (define kind (get-second wave))
          (define is-exact (function (number) (and (is-number number) (not (is-approximate number)))))
          (if (= kind 'formula) nothing
          (if (= kind 'samples)
              (do
                (define rate (get-third wave))
                (define count (count-items (rest (get-item-at wave 3))))
                (list (if (is-exact rate) (/ count rate) nothing) (/ count (evaluate-to-number rate))))
              (do
                (define frequency (get-item-at wave 3))
                (list (if (is-exact frequency) (/ 1 frequency) nothing) (/ 1 (evaluate-to-number frequency))))))))))

; The shortest time a source changes over, for the step size: a period, a sample. nothing if none.
(define find-shortest-detail
  (function (netlist)
    (fold-items
      (function (shortest part)
        (define wave (get-item-at part 4))
        (define detail
          (if (is-call-to 'wave wave)
              (if (= (get-second wave) 'samples) (/ 1 (evaluate-to-number (get-third wave)))
                  (do (define period (find-wave-period wave)) (if (= period nothing) nothing (get-second period))))
              nothing))
        (if (= detail nothing) shortest
        (if (= shortest nothing) detail (pick-smaller shortest detail))))
      nothing
      (netlist-sources netlist))))

; The least common multiple of two fractions: lcm of the numerators over gcd of the denominators.
(define find-fraction-multiple
  (function (a b)
    (/ (discrete-math 'lcm (get-numerator a) (get-numerator b))
       (discrete-math 'gcd (get-denominator a) (get-denominator b)))))

; a*m = b*n for small m and n, within a millionth. nothing if none.
(define find-decimal-multiple
  (function (a b)
    (define found nothing)
    (define m 1)
    (while (and (= found nothing) (<= m 64))
      (define candidate (* a m))
      (define n (round-to-integer (/ candidate b)))
      (if (and (>= n 1) (<= (take-absolute-value (- candidate (* n b))) (* candidate (/ 1 1000000))))
          (set found candidate))
      (set m (+ m 1)))
    found))

; ('period seconds) when every periodic source repeats together (nothing: only constants), or
; ('note text) saying why there is no such time.
(define find-common-period
  (function (netlist)
    (define note nothing)
    (define periods '())
    (map-items
      (function (part)
        (define wave (get-item-at part 4))
        (if (and (is-call-to 'wave wave) (= (get-second wave) 'formula) (= note nothing))
            (set note (join-texts (get-second part) " follows a formula of t, which has no period. Use sine, square, triangle or samples")))
        (define period (find-wave-period wave))
        (if (not (= period nothing)) (set periods (join-lists periods (list period)))))
      (netlist-sources netlist))
    (if (not (= note nothing)) (list 'note note)
    (if (is-empty periods) (list 'period nothing)
        (do
          (define shortest (fold-items (function (low period) (pick-smaller low (get-second period))) (get-second (first periods)) periods))
          (define common
            (if (has-item (function (period) (= (first period) nothing)) periods)
                (fold-items
                  (function (total period) (if (= total nothing) nothing (find-decimal-multiple total (get-second period))))
                  (get-second (first periods)) (rest periods))
                (fold-items (function (total period) (find-fraction-multiple total (first period)))
                            (first (first periods)) (rest periods))))
          (if (= common nothing) (list 'note "the sources repeat at periods with no common multiple")
          (if (> (/ common shortest) maximum-period-ratio) (list 'note "the sources only repeat together after a very long time")
              (list 'period common))))))))

; A rough time for the circuit to settle: the slowest R*C and L/R, from the largest and smallest parts.
(define estimate-settling-time
  (function (netlist)
    (define values-of
      (function (kind) (map-items (function (part) (get-item-at part 4)) (keep-items (function (part) (= (first part) kind)) (netlist-parts netlist)))))
    (define largest (function (values) (if (is-empty values) nothing (fold-items pick-larger (first values) values))))
    (define smallest (function (values) (if (is-empty values) nothing (fold-items pick-smaller (first values) values))))
    (define resistances (values-of 'resistor))
    (define capacitance (largest (values-of 'capacitor)))
    (define inductance (largest (values-of 'inductor)))
    (define slowest 0)
    (if (not (= capacitance nothing))
        (set slowest (pick-larger slowest (* capacitance (pick-larger 1 (fold-items (function (total r) (+ total r)) 0 resistances))))))
    (if (not (= inductance nothing))
        (do
          (define resistance (smallest resistances))
          (set slowest (pick-larger slowest (/ inductance (pick-larger (/ 1 1000) (if (= resistance nothing) 1 resistance)))))
          (if (not (= capacitance nothing))
              (set slowest (pick-larger slowest (evaluate-to-number (list '* 2 'π (list '^ (* inductance capacitance) (/ 1 2)))))))))
    (if (> slowest 0) (* 5 slowest) (/ 1 1000))))

; About 100 steps for the fastest change of the sources, 4 at least per point.
(define choose-substeps
  (function (netlist step)
    (define detail (find-shortest-detail netlist))
    (if (= detail nothing) (set detail step))
    (define wanted (floor (/ step (/ detail 100))))
    (if (< wanted (/ step (/ detail 100))) (set wanted (+ wanted 1)))
    (pick-larger 4 (pick-smaller maximum-substeps wanted))))

; ---- Runs ----

; From switch-on, everything at 0: count samples step apart, each made of substeps BDF2 steps.
; One floats per probe.
(define run-circuit-from-switch-on
  (function (netlist probes step count substeps)
    (define equations (build-node-equations netlist probes))
    (define h (/ step substeps))
    (define times (floats-range h h (* (- count 1) substeps)))
    (define inputs (map-items (function (part) (sample-wave (get-item-at part 4) times)) (netlist-sources netlist)))
    (define branches (list-netlist-branches netlist))
    (if (is-empty branches)
        (step-linear-system (first equations) (get-second equations) (get-third equations) inputs
                            h count substeps (get-item-at equations 3))
        (step-nonlinear-system (first equations) (get-second equations) (get-third equations) inputs
                               h count substeps (get-item-at equations 3) branches))))

(define raise-two-above
  (function (number)
    (define power 1)
    (while (< power number) (set power (* 2 power)))
    power))

; The steady state over one period, read at points times step apart. One floats per probe. nothing
; when diodes or transistors keep the circuit from settling, like in an oscillator.
(define run-circuit-steady-state
  (function (netlist probes period step points)
    (define detail (find-shortest-detail netlist))
    (set detail (if (= detail nothing) period (pick-smaller detail period)))
    (define branches (list-netlist-branches netlist))
    (define most-samples (if (is-empty branches) maximum-period-samples maximum-nonlinear-period-samples))
    (define count (pick-smaller most-samples (raise-two-above (floor (pick-larger 1024 (* 128 (/ period detail)))))))
    (define times (floats-range 0 (/ period count) count))
    (define inputs (map-items (function (part) (sample-wave (get-item-at part 4) times)) (netlist-sources netlist)))
    (define equations (build-node-equations netlist probes))
    (define tables
      (if (is-empty branches)
          (solve-periodic-linear-system (first equations) (get-second equations) (get-third equations) inputs
                                        period (get-item-at equations 3))
          (solve-periodic-nonlinear-system (first equations) (get-second equations) (get-third equations) inputs
                                           period (get-item-at equations 3) branches)))
    (define positions (floats-range 0 (/ (* step count) period) points))
    (if (= tables nothing) nothing
        (map-items (function (table) (floats-interpolate table positions)) tables))))

; simulate(circuit, duration, rate): one list per probe from switch-on, or the list alone for one.
(define simulate-circuit-samples
  (function (circuit duration rate)
    (define netlist (read-circuit-netlist circuit))
    (set rate (evaluate-to-number rate))
    (define count (round-to-integer (* (evaluate-to-number duration) rate)))
    (if (not (and (>= count 1) (<= count 200000))) (fail "simulate makes from 1 to 200000 samples: duration times rate"))
    (define probes (list-scope-probes netlist))
    (if (is-empty probes) (fail "simulate needs a probe, like probe(\"out\")"))
    (define step (/ 1 rate))
    (define runs (run-circuit-from-switch-on netlist probes step count (choose-substeps netlist step)))
    (define lists (map-items convert-wave-to-list runs))
    (if (= (count-items lists) 1) (first lists) (build-list lists))))
