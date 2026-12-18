; Measurements and pictures of quantum states. Exact amplitudes become floats here, once
; (crates/kernels/src/floats.rs), and pictures go to the page as plain data:
;
;   (picture (json-object "kind" "quantum" "view" "bloch" "qubits" 1 "steps" (...) "states" (...)))
;
; webui/src/quantum/quantum_view.ts reads it. Each state is {"amplitudes": [[re, im], ...],
; "bloch": [[x, y, z], ...]}. A state animated with t gets 120 states and "time": [0, 2*pi].

(define picture-frame-count 120)
(define page-precision 1000000000)

; ---- Numbers ----

(define expect-only-time
  (function (formula)
    (define others (keep-items (function (name) (not (= name 't))) (list-variables formula)))
    (if (not (is-empty others))
        (fail (join-texts "the amplitudes need numbers, got " (format-math formula) ". Give its unknowns a value")))
    formula))

; The formula at each time of times, as floats.
(define evaluate-formula-at-times
  (function (formula times)
    (floats-map (expect-only-time formula) 't times)))

; 6.1e-17 becomes 0: the page gets 9 decimals.
(define round-for-page
  (function (number) (/ (floor (+ (* number page-precision) 1/2)) page-precision)))

; 0.70711, 3 -> "0.707"
(define format-fixed-decimal
  (function (number places)
    (define scale (raise-two-to-ten places))
    (define scaled (floor (+ (* (if (< number 0) (- 0 number) number) scale) 1/2)))
    (define whole (floor (/ scaled scale)))
    (define digits (format-value (+ scale (- scaled (* whole scale)))))
    (join-texts (if (and (< number 0) (> scaled 0)) "-" "") (format-value whole) "."
                (slice-text digits 1 (count-items digits)))))

(define raise-two-to-ten
  (function (places)
    (define result 1)
    (while (> places 0) (set result (* result 10)) (set places (- places 1)))
    result))

; ---- Sampling ----

; (probability ...) and a number of shots -> (count ...), one count per basis state.
(define sample-basis-states
  (function (probabilities shots)
    (map-items (function (formula)
                 (if (contains-variable formula 't) (fail "measure needs numbers, got" (format-math formula))))
               probabilities)
    (define weights
      (floats (map-items (function (formula) (evaluate-formula-at-times formula (floats 0))) probabilities)))
    (define total (floats-sum weights))
    (if (or (not (> total 0)) (< (floats-min weights) 0))
        (fail "measure needs a state with a length above 0"))
    ; Draws in [0, total) land in the bin of their basis state. The bins after the last
    ; possible state close past total, so rounding never loses a draw.
    (define listed (rest (floats-to-list weights)))
    (define last-possible
      (fold-items (function (found index) (if (> (get-item-at listed index) 0) index found))
                  0 (count-to (count-items listed))))
    (define edges (list 0))
    (define running 0)
    (define index 0)
    (while (< index (count-items listed))
      (set running (+ running (get-item-at listed index)))
      (set edges (prepend (if (>= index last-possible) (+ total 1) running) edges))
      (set index (+ index 1)))
    (define draws (floats-multiply total (random-floats shots)))
    (rest (floats-to-list (floats-histogram draws (floats (reverse-items edges)))))))

; ---- Bloch vectors ----

; For each qubit: (mask partners). mask is 1 at the indexes whose qubit bit is 0; partners
; gives the index with that bit at 1.
(define build-qubit-layouts
  (function (qubit-count)
    (define size (raise-two qubit-count))
    (map-items
      (function (qubit)
        (define weight (raise-two (- qubit-count qubit)))
        (define bits (map-items (function (index) (read-bit index weight)) (count-to size)))
        (list (floats (map-items (function (bit) (- 1 bit)) bits))
              (floats (combine-items (function (index bit) (if (= bit 0) (+ index weight) index))
                                     (count-to size) bits))))
      (map-items (function (index) (+ index 1)) (count-to qubit-count)))))

; The direction of one qubit, from the state of all of them: x, y, z of its reduced density
; matrix. Length 1 for a qubit on its own, shorter when it is entangled.
(define find-bloch-vector
  (function (reals imaginaries sizes total layout)
    (define mask (first layout))
    (define partner-reals (floats-select reals (get-second layout)))
    (define partner-imaginaries (floats-select imaginaries (get-second layout)))
    ; a * conj(partner)
    (define real
      (floats-sum (floats-multiply mask (floats-map '(+ (* a c) (* b d)) '(a b c d)
                                                    reals imaginaries partner-reals partner-imaginaries))))
    (define imaginary
      (floats-sum (floats-multiply mask (floats-map '(+ (* b c) (* -1 a d)) '(a b c d)
                                                    reals imaginaries partner-reals partner-imaginaries))))
    (define zero (floats-sum (floats-multiply mask sizes)))
    (if (not (> total 0)) (list 0 0 0)
        (map-items round-for-page
          (list (/ (* 2 real) total) (/ (* -2 imaginary) total) (/ (- (* 2 zero) total) total))))))

(define group-in-pairs
  (function (items)
    (define pairs '())
    (while (not (is-empty items))
      (set pairs (prepend (list (first items) (get-second items)) pairs))
      (set items (rest (rest items))))
    (reverse-items pairs)))

; One frame: real and imaginary parts side by side, as floats. -> (pairs bloch-vectors sizes total)
(define describe-frame
  (function (interleaved layouts)
    (define reals (floats-pick interleaved 0 2))
    (define imaginaries (floats-pick interleaved 1 2))
    (define sizes (floats-map '(+ (* a a) (* b b)) '(a b) reals imaginaries))
    (define total (floats-sum sizes))
    (list (group-in-pairs (map-items round-for-page (rest (floats-to-list interleaved))))
          (map-items (function (layout) (find-bloch-vector reals imaginaries sizes total layout)) layouts)
          sizes
          total)))

; A state, a list of (real imaginary) formulas, at each time: one frame per time.
(define describe-state-frames
  (function (parts times layouts)
    (define frame-count (floats-count times))
    ; joined holds every part at every time, part after part: frame f is every frame-count-th.
    (define joined (floats (reverse-items (fold-items (function (found pair)
                            (prepend (evaluate-formula-at-times (get-second pair) times)
                                     (prepend (evaluate-formula-at-times (first pair) times) found)))
                          '() parts))))
    (map-items (function (frame) (describe-frame (floats-pick joined frame frame-count) layouts))
               (count-to frame-count))))

; ---- The picture ----

; For the terminal: the probabilities, or the Bloch vectors, of one frame.
(define describe-quantum-text
  (function (view qubit-count steps frame is-animated)
    (define lines '())
    (if (= view "circuit")
        (set lines (list (join-texts "circuit of " (format-value qubit-count) " qubits: "
          (join-with ", " (map-items (function (step)
                                       (join-texts (if (> (get-third step) 0) "controlled " "") (first step) " on "
                                                   (join-with "," (map-items format-value (get-second step)))))
                                     steps))))))
    (if (= view "bloch")
        (set lines (join-lists lines
          (combine-items (function (qubit vector)
                           (join-texts "qubit " (format-value qubit) ": x = " (format-fixed-decimal (first vector) 3)
                                       ", y = " (format-fixed-decimal (get-second vector) 3)
                                       ", z = " (format-fixed-decimal (get-third vector) 3)))
                         (map-items (function (index) (+ index 1)) (count-to qubit-count))
                         (get-second frame))))
        (do
          (define total (get-item-at frame 3))
          (define sizes (rest (floats-to-list (get-third frame))))
          (set lines (join-lists lines
            (keep-items (function (line) (not (= line nothing)))
              (combine-items
                (function (index size)
                  (define chance (if (> total 0) (/ size total) 0))
                  (if (> chance 1/1000000000000)
                      (join-texts "|" (write-bits index qubit-count) ">  " (format-fixed-decimal (* 100 chance) 1) "%")
                      nothing))
                (count-to (count-items sizes)) sizes))))))
    (if is-animated (set lines (join-lists lines (list "(animated with t: open it in lunarsolve --web)"))))
    (join-with "\n" lines)))

; view: "bloch", "bars" or "circuit". steps: (label (qubit ...) control-count) each. states:
; lists of (real imaginary) formulas. A bloch or bars state with t is animated.
(define build-quantum-picture
  (function (view qubit-count steps states)
    (define is-animated
      (and (not (= view "circuit"))
           (has-item (function (pair) (or (contains-variable (first pair) 't) (contains-variable (get-second pair) 't)))
                     (first states))))
    (define layouts (build-qubit-layouts qubit-count))
    (define frames
      (if is-animated
          (describe-state-frames (first states)
            (floats-map '(* 2 π x (^ count -1)) '(x count) (floats-range 0 1 picture-frame-count) picture-frame-count)
            layouts)
          (map-items (function (state) (first (describe-state-frames state (floats 0) layouts))) states)))
    (define shown (if is-animated (first frames) (get-item-at frames (- (count-items frames) 1))))
    (define fields
      (list 'json-object "kind" "quantum"
        "text" (describe-quantum-text view qubit-count steps shown is-animated)
        "view" view "qubits" qubit-count
        "steps" (map-items (function (step)
                             (list 'json-object "label" (first step) "qubits" (get-second step)
                                   "controls" (get-third step)))
                           steps)
        "states" (map-items (function (frame)
                              (list 'json-object "amplitudes" (first frame) "bloch" (get-second frame)))
                            frames)))
    (list 'picture
      (if is-animated
          (join-lists fields (list "time" (list 0 (floats-get (floats-map '(* 2 π) 'x (floats 0)) 0))))
          fields))))

(define split-state
  (function (state)
    (map-items (function (amplitude) (expect-complex-parts "quantum" amplitude)) (rest state))))

(document 'circuit "Quantum" "circuit(start, steps...)" "Draws a circuit, with the bars of the state and the Bloch sphere of each qubit after any step."
  '(("start" "how many qubits, all at |0>, or a state")
   ("steps..." "[gate, qubits...], like [H, 1] or [CNOT, 1, 2]. A name first labels the box: [\"QFT\", qft(2), 1, 2]"))
  "circuit(2, [H, 1], [CNOT, 1, 2])")

(define math:circuit
  (function (arguments)
    (define circuit (read-circuit "circuit" arguments))
    (define states (run-circuit-steps (first circuit) (get-second circuit)))
    (build-quantum-picture "circuit" (count-state-qubits (first circuit))
      (map-items
        (function (step)
          (define found
            (if (= (get-third step) nothing) (describe-gate (first step)) (list (get-third step) 0)))
          (list (first found) (get-second step) (get-second found)))
        (get-second circuit))
      (map-items split-state states))))

(document 'bloch "Quantum" "bloch(state)" "Draws each qubit on a Bloch sphere. A qubit entangled with others gets a shorter arrow. t animates it."
  '(("state" "a vector of 2^n amplitudes"))
  "bloch(ket(\"+\"))")

(define math:bloch
  (function (state)
    (expect-state "bloch" state)
    (build-quantum-picture "bloch" (count-state-qubits state) '() (list (split-state state)))))

(document 'show_state "Quantum" "show_state(state)" "Draws the probability of each basis state, colored by its phase. t animates it."
  '(("state" "a vector of 2^n amplitudes"))
  "show_state(ket(\"+-\"))")

(define math:show_state
  (function (state)
    (expect-state "show_state" state)
    (build-quantum-picture "bars" (count-state-qubits state) '() (list (split-state state)))))
