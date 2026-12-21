; Op-amps, switches, current probes and transformers for circuits.lisp.
;
;   amp = schematic(
;     voltage_source("in", 0, sine(0.1, 1e3)), opamp("in", "fb", "out"),
;     resistor("out", "fb", 9e3), resistor("fb", 0, 1e3), probe("in"), probe("out"))
;
; In a (part kind plus minus value extra...):
;   opamp           +input, -input, nothing (ideal) or (low high) rails, the output
;   switch          the two ends, when it is closed: (times closes opens) or a wave, above 0 closed
;   current_probe   from, to, the label of its scope channel
;   transformer     the primary's two ends, (ratio henries coupling), the secondary's two ends
;
; An ideal op-amp holds its inputs at the same voltage with whatever output it takes: a nullor in
; the node equations, so transfer gives exact gains. With rails, its output is a smooth limit of
; gain*(plus - minus), a branch of the nonlinear kernel. A switch is a conductance that the kernels
; add to G while it is closed. A current probe is a voltage source of 0 V: its current is an unknown.

; An op-amp with rails: its gain before the limits.
(define opamp-gain 100000)
; A closed switch, and an open one.
(define switch-on-ohms (/ 1 100))
(define switch-off-ohms 1000000000)

; ---- Op-amps ----

(document 'opamp "Circuits" "opamp(plus, minus, out, rails)" "An op-amp: the output moves until the two inputs are at the same voltage, through the feedback. Ideal without rails."
  '(("plus, minus" "the + and − inputs. They take no current")
   ("out" "the output, driven against the ground")
   ("rails" "optional: the output stays between -rails and rails volts, like 15. Or two numbers: low, high, like 0, 5. Then a comparator works too"))
  "opamp(\"in\", \"fb\", \"out\")")

(define math:opamp
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 3) (> count 5)) (fail "opamp expects 3 nodes, like opamp(\"in\", \"fb\", \"out\")"))
    (define rails
      (if (= count 3) nothing
      (if (= count 4)
          (do (define high (expect-part-value "opamp" (get-item-at arguments 3)))
              (list (multiply -1 high) high))
          (list (expect-wave-number "opamp" "the low rail" (get-item-at arguments 3))
                (expect-wave-number "opamp" "the high rail" (get-item-at arguments 4))))))
    (if (and (not (= rails nothing)) (is-number (first rails)) (is-number (get-second rails))
             (>= (first rails) (get-second rails)))
        (fail "opamp expects the low rail below the high one"))
    (define part (build-part 'opamp "opamp" (first arguments) (get-second arguments) rails))
    (define out (read-node-name "opamp" (get-third arguments)))
    (if (contains-item (list (get-third part) (get-item-at part 3)) out)
        (fail "opamp: the output" out "is also an input"))
    (join-lists part (list out))))

; The output of an op-amp with rails, as a branch: its row says out = mid + half*tanh(gain*v/half),
; v the voltage between the inputs. unknown: the op-amp's own current, whose row this is.
(define build-opamp-branch
  (function (part unknown)
    (define rails (get-item-at part 4))
    (define low (first rails))
    (define high (get-second rails))
    (define mid (/ (+ low high) 2))
    (define half (/ (- high low) 2))
    (define limited (list 'tanh (list '* (/ opamp-gain half) 'v)))
    (list -1 unknown (- (get-third part) 1) (- (get-item-at part 3) 1)
          (list '+ mid (list '* half limited))
          (list '* opamp-gain (list '+ 1 (list '* -1 (list '^ limited 2))))
          nothing nothing)))

; ---- Switches ----

(document 'switch "Circuits" "switch(a, b, closes, opens)" "A switch between a and b that closes at a time, or opens, or follows a wave: closed while the wave is above 0."
  '(("a, b" "the nodes")
   ("closes" "the time it closes, in seconds. Or a wave like square(1, 50e3, 0.4): closed while it is above 0")
   ("opens" "optional: the time it opens. switch(a, b, 0, 1e-3) is closed from the start, and opens at 1 ms"))
  "switch(\"a\", \"b\", 1e-3)")

(define math:switch
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 3) (> count 4)) (fail "switch expects 2 nodes and a time, like switch(\"a\", \"b\", 1e-3)"))
    (define timing (get-third arguments))
    (define schedule
      (if (is-call-to 'wave timing)
          (if (= count 4) (fail "switch follows a wave, or closes and opens at times: not both") timing)
          (do
            (define closes (expect-wave-number "switch" "the time it closes" timing))
            (define opens (if (= count 4) (expect-wave-number "switch" "the time it opens" (get-item-at arguments 3)) nothing))
            (if (and (is-number closes) (< closes 0)) (fail "switch expects times from 0"))
            (if (and (not (= opens nothing)) (is-number opens) (is-number closes) (<= opens closes))
                (if (= closes 0) (fail "switch expects the time it opens above 0")
                    (fail "switch expects the time it opens after the time it closes")))
            (list 'times closes opens))))
    (build-part 'switch "switch" (first arguments) (get-second arguments) schedule)))

(define is-timed-schedule (function (schedule) (= (first schedule) 'times)))

; Is the switch closed long after its last change? For a wave, nothing: it never stops.
(define find-final-switch-state
  (function (schedule)
    (if (not (is-timed-schedule schedule)) nothing
        (if (= (get-third schedule) nothing) 1 0))))

; 1 while closed, 0 while open, at each time: floats. Times step h apart, from start.
(define sample-switch
  (function (schedule start h count)
    (if (is-timed-schedule schedule)
        (do
          ; The first step at or after a time, from 0 to count.
          (define find-step
            (function (time)
              (if (= time nothing) count
                  (do
                    (define position (/ (- (evaluate-to-number time) start) h))
                    (define index (floor (+ position (/ 1 1000000))))
                    (if (< index position) (set index (+ index 1)))
                    (pick-larger 0 (pick-smaller count index))))))
          (define closes (find-step (get-second schedule)))
          (define opens (pick-larger closes (find-step (get-third schedule))))
          (floats-join (floats-range 0 0 closes)
                       (floats-join (floats-range 1 0 (- opens closes)) (floats-range 0 0 (- count opens)))))
        ; -floor(-w/|w|) is 1 above 0, and 0 otherwise.
        (floats-map '(* -1 (floor (* -1 w (^ (+ (abs w) 1/1000000000000000000000000000000) -1)))) '(w)
                    (sample-wave schedule (floats-range start h count))))))

; ---- Current probes ----

(document 'current_probe "Circuits" "current_probe(from, to, label)" "A scope channel in amperes: the current in the wire from one node to the other. Put it in series, like a meter."
  '(("from, to" "the nodes it joins: it has 0 V between them")
   ("label" "optional: a name for the channel"))
  "current_probe(\"a\", \"out\")")

(define math:current_probe
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 2) (> count 3)) (fail "current_probe expects 2 nodes, like current_probe(\"a\", \"out\")"))
    (define label (if (= count 3) (get-third arguments) nothing))
    (if (and (not (= label nothing)) (not (is-text label)))
        (fail "current_probe expects its label as a text, got" (format-math label)))
    (build-part 'current_probe "current_probe" (first arguments) (get-second arguments) label)))

; ---- Transformers ----

(document 'transformer "Circuits" "transformer(a, b, c, d, ratio, henries, coupling)" "Two coils on one core: a to b is the primary, c to d the secondary. The secondary has ratio times fewer turns."
  '(("a, b" "the primary's ends")
   ("c, d" "the secondary's ends. a and c are the dotted ends: they rise together")
   ("ratio" "the primary's turns over the secondary's, like 10 for 230 V to 23 V")
   ("henries" "optional: the primary's inductance, 10 by default")
   ("coupling" "optional: from 0 to 1, how much of the field both coils share. 1 by default"))
  "transformer(\"in\", 0, \"out\", 0, 10)")

(define math:transformer
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 5) (> count 7)) (fail "transformer expects 4 nodes and a ratio, like transformer(\"in\", 0, \"out\", 0, 10)"))
    (define ratio (expect-part-value "transformer" (get-item-at arguments 4)))
    (define henries (if (>= count 6) (expect-part-value "transformer" (get-item-at arguments 5)) 10))
    (define coupling (if (= count 7) (expect-part-value "transformer" (get-item-at arguments 6)) 1))
    (if (and (is-number coupling) (> coupling 1)) (fail "transformer expects a coupling from 0 to 1"))
    (define primary (build-part 'transformer "transformer" (first arguments) (get-second arguments) (list ratio henries coupling)))
    (define secondary (build-part 'transformer "transformer" (get-third arguments) (get-item-at arguments 3) nothing))
    (join-lists primary (list (get-third secondary) (get-item-at secondary 3)))))

; (L1 L2 M) of a transformer's amount: the secondary has L1/ratio², M = coupling*sqrt(L1*L2).
(define find-transformer-inductances
  (function (amount)
    (define ratio (first amount))
    (define henries (get-second amount))
    (list henries (divide henries (multiply ratio ratio)) (divide (multiply (get-third amount) henries) ratio))))
