; Quantum computing with exact amplitudes. A state of n qubits is a vector of 2^n complex
; numbers, a gate a unitary matrix. Qubit 1 is the leftmost: ket("10") has qubit 1 at 1.
;
;   ket("0+")                       |0> and |+> side by side
;   H * ket("0")                    a gate on a state
;   circuit_state(2, [H, 1], [CNOT, 1, 2])   gates on qubits, from |00>: a Bell state
;   circuit(2, [H, 1], [CNOT, 1, 2])         the same, drawn with its bars and Bloch spheres
;   bloch(state), show_state(state), measure(state, 1000)
;
; The work on numbers (sampling, the pictures) is native, in vm/src/quantum.rs.

(load "complex.lisp")

(define maximum-qubits 8)

; ---- Bits and sizes ----

(define raise-two
  (function (exponent)
    (define result 1)
    (while (> exponent 0)
      (set result (* result 2))
      (set exponent (- exponent 1)))
    result))

; 8 -> 3. Nothing for a size that is not a power of two.
(define count-qubits-of-size
  (function (size)
    (define count 0)
    (define power 1)
    (while (< power size)
      (set power (* power 2))
      (set count (+ count 1)))
    (if (and (= power size) (> count 0)) count nothing)))

; The bit of index that weighs weight (a power of two): 0 or 1.
(define read-bit
  (function (index weight)
    (- (floor (/ index weight)) (* 2 (floor (/ index (* 2 weight)))))))

; 5, 3 qubits -> "101"
(define write-bits
  (function (index qubit-count)
    (define text "")
    (define weight (raise-two (- qubit-count 1)))
    (while (>= weight 1)
      (set text (join-texts text (if (= (read-bit index weight) 1) "1" "0")))
      (set weight (/ weight 2)))
    text))

; ---- Checks ----

(define is-state
  (function (value)
    (and (is-vector value) (not (= (count-qubits-of-size (count-vector-items value)) nothing)))))

(define expect-state
  (function (name value)
    (if (not (is-state value))
        (fail name "expects a state: a vector of 2, 4, 8... amplitudes, got" (describe-shape value)))
    (if (> (count-qubits-of-size (count-vector-items value)) maximum-qubits)
        (fail name "works on up to 8 qubits"))
    value))

(define count-state-qubits
  (function (state) (count-qubits-of-size (count-vector-items state))))

(define expect-gate
  (function (name value)
    (if (not (and (is-square-matrix value)
                  (not (= (count-qubits-of-size (count-matrix-rows value)) nothing))))
        (fail name "expects a gate: a square matrix of size 2, 4, 8..., got" (describe-shape value)))
    value))

(define expect-qubit-count
  (function (name count)
    (if (not (and (is-integer count) (>= count 1) (<= count maximum-qubits)))
        (fail name "expects a number of qubits from 1 to 8, got" (format-math count)))
    count))

; qubit or [qubit, ...] -> (qubit ...), each from 1 to qubit-count, all different.
(define read-qubit-positions
  (function (name value qubit-count)
    (define qubits (if (is-math-list value) (rest value) (list value)))
    (define seen '())
    (map-items
      (function (qubit)
        (if (not (and (is-integer qubit) (>= qubit 1) (<= qubit qubit-count)))
            (fail name "expects qubits from 1 to" (format-value qubit-count) ", got" (format-math qubit)))
        (if (contains-item seen qubit) (fail name "uses qubit" (format-value qubit) "twice"))
        (set seen (prepend qubit seen)))
      qubits)
    qubits))

; ---- Applying gates ----

; The amplitude of each basis state after the gate, on the qubits it acts on. The gate's first
; qubit is its most significant bit. Only the needed products are computed: 2^k per amplitude.
(define apply-gate-to-amplitudes
  (function (amplitudes qubit-count gate-rows qubits)
    (define gate-qubit-count (count-items qubits))
    (define weights (map-items (function (qubit) (raise-two (- qubit-count qubit))) qubits))
    (define gate-weights (reverse-items (map-items raise-two (count-to gate-qubit-count))))
    ; offsets: for each gate index c, where its bits land in a state index.
    (define offsets
      (map-items
        (function (gate-index)
          (sum-items (combine-items (function (gate-weight weight) (* (read-bit gate-index gate-weight) weight))
                                    gate-weights weights)))
        (count-to (count-items gate-rows))))
    (map-items
      (function (index)
        (define row-index
          (sum-items (combine-items (function (gate-weight weight) (* (read-bit index weight) gate-weight))
                                    gate-weights weights)))
        (define base (- index (get-item-at offsets row-index)))
        (define total 0)
        (define row (get-item-at gate-rows row-index))
        (define remaining-offsets offsets)
        (while (not (is-empty row))
          (if (not (= (first row) 0))
              (set total (add total (multiply (first row)
                                              (get-item-at amplitudes (+ base (first remaining-offsets)))))))
          (set row (rest row))
          (set remaining-offsets (rest remaining-offsets)))
        (simplify-amplitude total))
      (count-to (raise-two qubit-count)))))

; Writes a + b*i with simple parts, so sqrt(2)/2*sqrt(2)/2 becomes 1/2.
(define simplify-amplitude
  (function (amplitude)
    (define parts (split-complex amplitude))
    (if (= parts nothing) (math:simplify amplitude)
        (build-complex-number (math:simplify (math:expand (first parts)))
                              (math:simplify (math:expand (get-second parts)))))))

(define apply-gate-to-state
  (function (state gate qubits)
    (build-list (apply-gate-to-amplitudes (rest state) (count-state-qubits state)
                                          (get-matrix-rows gate) qubits))))

; The basis state |index> of qubit-count qubits, as a list.
(define build-basis-amplitudes
  (function (index qubit-count)
    (map-items (function (other) (if (= other index) 1 0)) (count-to (raise-two qubit-count)))))

; The whole matrix of gate on these qubits of qubit-count: its columns are the gate on each
; basis state.
(define expand-gate
  (function (gate qubits qubit-count)
    (define gate-rows (get-matrix-rows gate))
    (build-matrix
      (transpose-rows
        (map-items
          (function (index)
            (apply-gate-to-amplitudes (build-basis-amplitudes index qubit-count) qubit-count gate-rows qubits))
          (count-to (raise-two qubit-count)))))))

; ---- States ----

(define half-root-two (list '* 1/2 (list '^ 2 1/2)))

; One character of a ket: its two amplitudes.
(define read-ket-character
  (function (character)
    (if (= character "0") (list 1 0)
    (if (= character "1") (list 0 1)
    (if (= character "+") (list half-root-two half-root-two)
    (if (= character "-") (list half-root-two (multiply -1 half-root-two))
    (if (= character "i") (list half-root-two (multiply half-root-two 'ⅈ))
        (fail "ket reads 0, 1, +, - and i, like ket(\"01+\"), got" character))))))))

(define tensor-items
  (function (left right)
    (fold-items
      (function (found item)
        (join-lists found (map-items (function (other) (multiply item other)) right)))
      '()
      left)))

(document 'ket "Quantum" "ket(bits)" "A state of qubits: ket(\"01\") is |01>. Each character is a qubit: 0, 1, +, - or i."
  '(("bits" "a text like \"0\", \"10\" or \"+-\". Or a number then a count of qubits: ket(3, 2) is |11>"))
  "ket(\"+\")")

(define math:ket
  (function (arguments)
    (define count (count-items arguments))
    (if (= count 2)
        (do
          (define qubit-count (expect-qubit-count "ket" (get-second arguments)))
          (define index (first arguments))
          (if (not (and (is-integer index) (>= index 0) (< index (raise-two qubit-count))))
              (fail "ket(number, qubits) expects a number from 0 to 2^qubits - 1, got" (format-math index)))
          (build-list (build-basis-amplitudes index qubit-count)))
    (if (and (= count 1) (is-text (first arguments)) (> (count-items (first arguments)) 0)
             (<= (count-items (first arguments)) maximum-qubits))
        (do
          (define text (first arguments))
          (define amplitudes (list 1))
          (define position 0)
          (while (< position (count-items text))
            (set amplitudes (tensor-items amplitudes (read-ket-character (get-character text position))))
            (set position (+ position 1)))
          (build-list (map-items simplify-amplitude amplitudes)))
        (fail "write ket(\"01\"), with up to 8 characters 0, 1, +, - or i, or ket(number, qubits)")))))

(document 'probabilities "Quantum" "probabilities(state)" "The chance of each basis state when you measure: |amplitude|^2."
  '(("state" "a vector of 2^n amplitudes"))
  "probabilities(ket(\"+\"))")

(define list-probabilities
  (function (state)
    (map-items
      (function (amplitude)
        (define parts (expect-complex-parts "probabilities" amplitude))
        (math:simplify (math:expand (add (multiply (first parts) (first parts))
                                         (multiply (get-second parts) (get-second parts))))))
      (rest state))))

(define math:probabilities
  (function (state) (build-list (list-probabilities (expect-state "probabilities" state)))))

(document 'measure "Quantum" "measure(state, shots)" "Measures shots copies of the state: how many times each basis state came out."
  '(("state" "a vector of 2^n amplitudes")
   ("shots" "how many measurements, up to 1000000"))
  "measure(ket(\"+\"), 100)")

(define math:measure
  (function (state shots)
    (expect-state "measure" state)
    (if (not (and (is-integer shots) (>= shots 1) (<= shots 1000000)))
        (fail "measure expects from 1 to 1000000 shots, got" (format-math shots)))
    (define qubit-count (count-state-qubits state))
    (define counts (quantum-sample (list-probabilities state) shots))
    (build-list
      (keep-items (function (pair) (not (= pair nothing)))
        (map-items
          (function (index)
            (define count (get-item-at counts index))
            (if (= count 0) nothing (build-list (list (write-bits index qubit-count) count))))
          (count-to (count-items counts)))))))

(document 'collapse "Quantum" "collapse(state, qubit, bit)" "The state after measuring qubit and reading bit: the other amplitudes go, the rest is scaled back to length 1."
  '(("state" "a vector of 2^n amplitudes")
   ("qubit" "which qubit was measured, from 1")
   ("bit" "what it read, 0 or 1"))
  "collapse(ket(\"++\"), 1, 0)")

(define math:collapse
  (function (state qubit bit)
    (expect-state "collapse" state)
    (define qubit-count (count-state-qubits state))
    (read-qubit-positions "collapse" qubit qubit-count)
    (if (not (or (= bit 0) (= bit 1))) (fail "collapse reads a bit 0 or 1, got" (format-math bit)))
    (define weight (raise-two (- qubit-count qubit)))
    (define probabilities (list-probabilities state))
    (define kept-probability
      (math:simplify (sum-items
        (map-items (function (index) (if (= (read-bit index weight) bit) (get-item-at probabilities index) 0))
                   (count-to (count-items probabilities))))))
    (if (= kept-probability 0) (fail "this state never reads" (format-value bit) "on qubit" (format-value qubit)))
    (define scale (math:sqrt kept-probability))
    (build-list
      (map-items
        (function (index)
          (if (= (read-bit index weight) bit)
              (simplify-amplitude (divide (get-item-at (rest state) index) scale))
              0))
        (count-to (count-items probabilities))))))

; ---- Gates ----

(define build-complex-exponential
  (function (angle)
    (build-complex-number (math:cos angle) (math:sin angle))))

(define build-gate
  (function (rows) (build-matrix (map-items (function (row) (map-items simplify-amplitude row)) rows))))

; The library builds its gates before calculus.math defines expand: their items are simple already.
(define build-fixed-gate build-matrix)

(define gate-x (build-fixed-gate '((0 1) (1 0))))
(define gate-y (build-fixed-gate (list (list 0 (multiply -1 'ⅈ)) (list 'ⅈ 0))))
(define gate-z (build-fixed-gate '((1 0) (0 -1))))
(define gate-h (build-fixed-gate (list (list half-root-two half-root-two)
                                 (list half-root-two (multiply -1 half-root-two)))))
(define gate-s (build-fixed-gate (list (list 1 0) (list 0 'ⅈ))))
(define gate-t (build-fixed-gate (list (list 1 0) (list 0 (build-complex-number half-root-two half-root-two)))))
(define gate-cnot (build-fixed-gate '((1 0 0 0) (0 1 0 0) (0 0 0 1) (0 0 1 0))))
(define gate-cz (build-fixed-gate '((1 0 0 0) (0 1 0 0) (0 0 1 0) (0 0 0 -1))))
(define gate-swap (build-fixed-gate '((1 0 0 0) (0 0 1 0) (0 1 0 0) (0 0 0 1))))
(define gate-ccx
  (build-fixed-gate (map-items (function (row) (map-items (function (column) (if (= column (if (>= row 6) (- 13 row) row)) 1 0)) (count-to 8)))
                         (count-to 8))))

(document 'X "Quantum" "X" "The NOT gate: swaps |0> and |1>. Half turn around x on the Bloch sphere." '() "X * ket(\"0\")")
(define math:X gate-x)
(document 'Y "Quantum" "Y" "Half turn around y on the Bloch sphere." '() "Y * ket(\"0\")")
(define math:Y gate-y)
(document 'Z "Quantum" "Z" "Flips the sign of |1>: |+> becomes |->. Half turn around z." '() "Z * ket(\"+\")")
(define math:Z gate-z)
(document 'H "Quantum" "H" "The Hadamard gate: |0> becomes |+>, |1> becomes |->." '() "H * ket(\"0\")")
(define math:H gate-h)
(document 'S "Quantum" "S" "Quarter turn around z: |1> gets the phase i. S*S is Z." '() "S * S")
(define math:S gate-s)
(document 'T "Quantum" "T" "Eighth turn around z: |1> gets the phase exp(i*pi/4). T*T is S." '() "T * T")
(define math:T gate-t)
(document 'CNOT "Quantum" "CNOT" "Controlled NOT on 2 qubits: flips the second when the first is 1." '() "CNOT * ket(\"10\")")
(define math:CNOT gate-cnot)
(document 'CZ "Quantum" "CZ" "Controlled Z on 2 qubits: flips the sign of |11>." '() "CZ")
(define math:CZ gate-cz)
(document 'SWAP "Quantum" "SWAP" "Swaps 2 qubits." '() "SWAP * ket(\"10\")")
(define math:SWAP gate-swap)
(document 'CCX "Quantum" "CCX" "The Toffoli gate on 3 qubits: flips the third when the first two are 1." '() "CCX * ket(\"110\")")
(define math:CCX gate-ccx)

(document 'Rx "Quantum" "Rx(angle)" "Turns a qubit by angle around x on the Bloch sphere."
  '(("angle" "in radians")) "Rx(pi) * ket(\"0\")")
(define math:Rx
  (function (angle)
    (define c (math:cos (divide angle 2)))
    (define s (multiply -1 (multiply (math:sin (divide angle 2)) 'ⅈ)))
    (build-gate (list (list c s) (list s c)))))

(document 'Ry "Quantum" "Ry(angle)" "Turns a qubit by angle around y on the Bloch sphere. Real amplitudes."
  '(("angle" "in radians")) "Ry(pi/2) * ket(\"0\")")
(define math:Ry
  (function (angle)
    (define c (math:cos (divide angle 2)))
    (define s (math:sin (divide angle 2)))
    (build-gate (list (list c (multiply -1 s)) (list s c)))))

(document 'Rz "Quantum" "Rz(angle)" "Turns a qubit by angle around z on the Bloch sphere."
  '(("angle" "in radians")) "Rz(pi/2)")
(define math:Rz
  (function (angle)
    (build-gate (list (list (build-complex-exponential (multiply -1/2 angle)) 0)
                      (list 0 (build-complex-exponential (multiply 1/2 angle)))))))

(document 'phase "Quantum" "phase(angle)" "Multiplies |1> by exp(i*angle). phase(pi) is Z, phase(pi/2) is S."
  '(("angle" "in radians")) "phase(pi/4) == T")
(define math:phase
  (function (angle)
    (build-gate (list (list 1 0) (list 0 (build-complex-exponential angle))))))

; ---- Building gates ----

(document 'tensor "Quantum" "tensor(a, b, ...)" "The tensor product of states or of gates: qubits side by side."
  '(("a, b, ..." "vectors, or matrices"))
  "tensor(ket(\"1\"), ket(\"0\"))")

(define math:tensor
  (function (arguments)
    (if (< (count-items arguments) 1) (fail "write tensor(a, b), with states or gates"))
    (if (has-item (function (item) (not (or (is-vector item) (is-matrix item)))) arguments)
        (fail "tensor expects vectors or matrices"))
    (if (is-vector (first arguments))
        (do
          (if (has-item (function (item) (not (is-vector item))) arguments)
              (fail "tensor expects only vectors or only matrices"))
          (build-list (map-items simplify-amplitude
            (fold-items (function (found item) (tensor-items found (rest item))) (list 1) arguments))))
        (do
          (if (has-item (function (item) (not (is-matrix item))) arguments)
              (fail "tensor expects only vectors or only matrices"))
          (build-gate
            (fold-items
              (function (found item)
                (fold-items
                  (function (rows row)
                    (join-lists rows (map-items (function (other) (tensor-items row other)) (get-matrix-rows item))))
                  '()
                  found))
              (list (list 1))
              arguments))))))

(document 'dagger "Quantum" "dagger(m)" "The conjugate transpose. A gate U is unitary when dagger(U) * U is the identity."
  '(("m" "a matrix, or a vector"))
  "dagger(S) * S")

(define conjugate-item
  (function (item)
    (define parts (expect-complex-parts "dagger" item))
    (simplify-amplitude (build-complex-number (first parts) (multiply -1 (get-second parts))))))

(define math:dagger
  (function (value)
    (if (is-vector value) (build-list (map-items conjugate-item (rest value)))
        (build-matrix (map-items (function (row) (map-items conjugate-item row))
                                 (transpose-rows (get-matrix-rows (expect-matrix "dagger" value))))))))

(document 'on "Quantum" "on(gate, qubits, n)" "The matrix of a gate on some qubits of n. on(H, 1, 2) is tensor(H, identity(2))."
  '(("gate" "a gate of 2^k rows")
   ("qubits" "a qubit, or a list of k qubits, from 1")
   ("n" "how many qubits in all"))
  "on(X, 2, 2)")

(define math:on
  (function (gate qubits qubit-count)
    (expect-gate "on" gate)
    (expect-qubit-count "on" qubit-count)
    (define positions (read-qubit-positions "on" qubits qubit-count))
    (check-gate-fits "on" gate positions)
    (expand-gate gate positions qubit-count)))

(define check-gate-fits
  (function (name gate positions)
    (if (not (= (count-qubits-of-size (count-matrix-rows gate)) (count-items positions)))
        (fail name "got a gate on" (format-value (count-qubits-of-size (count-matrix-rows gate)))
              "qubits for" (format-value (count-items positions)) "qubits"))))

(document 'controlled "Quantum" "controlled(gate, control, target, n)" "The gate, run only when the control qubit is 1. controlled(X) is CNOT."
  '(("gate" "a gate")
   ("control" "the control qubit, or a list of them. Optional")
   ("target" "the qubit of the gate, or a list. Optional")
   ("n" "how many qubits in all. Optional"))
  "controlled(Z)")

; (I 0)
; (0 G)
(define build-controlled-gate
  (function (gate)
    (define size (count-matrix-rows gate))
    (define zero-row (make-row-of size 0))
    (build-matrix
      (join-lists (map-items (function (row) (join-lists row zero-row)) (make-identity-rows size))
                  (map-items (function (row) (join-lists zero-row row)) (get-matrix-rows gate))))))

(define math:controlled
  (function (arguments)
    (define count (count-items arguments))
    (if (not (or (= count 1) (= count 4)))
        (fail "write controlled(gate) or controlled(gate, control, target, n)"))
    (define gate (expect-gate "controlled" (first arguments)))
    (if (= count 1) (build-controlled-gate gate)
        (do
          (define qubit-count (expect-qubit-count "controlled" (get-item-at arguments 3)))
          (define controls (read-qubit-positions "controlled" (get-second arguments) qubit-count))
          (define targets (read-qubit-positions "controlled" (get-third arguments) qubit-count))
          (define positions (join-lists controls targets))
          (read-qubit-positions "controlled" (build-list positions) qubit-count)
          (define full
            (fold-items (function (found control) (build-controlled-gate found)) gate controls))
          (check-gate-fits "controlled" full positions)
          (expand-gate full positions qubit-count)))))

; ---- Algorithms ----

(document 'qft "Quantum" "qft(n)" "The quantum Fourier transform on n qubits: the FFT of the amplitudes, as a gate."
  '(("n" "how many qubits, 1 to 4"))
  "show_state(qft(3) * ket(\"001\"))")

; Row j, column k: exp(2*pi*i*j*k/N)/sqrt(N)
(define math:qft
  (function (qubit-count)
    (if (not (and (is-integer qubit-count) (>= qubit-count 1) (<= qubit-count 4)))
        (fail "qft expects from 1 to 4 qubits, got" (format-math qubit-count)))
    (define size (raise-two qubit-count))
    (define scale (raise (math:sqrt size) -1))
    (build-gate
      (map-items
        (function (row)
          (map-items
            (function (column)
              (multiply scale (build-complex-exponential (multiply (/ (* 2 (mod-two-pi-turns (* row column) size)) size) 'π))))
            (count-to size)))
        (count-to size)))))

; j*k mod N: exp only needs the turn modulo a whole one.
(define mod-two-pi-turns
  (function (product size) (- product (* size (floor (/ product size))))))

(document 'oracle "Quantum" "oracle(bits)" "Flips the sign of one basis state, the one Grover's search looks for."
  '(("bits" "the marked state, like \"101\""))
  "oracle(\"11\")")

(define math:oracle
  (function (bits)
    (if (not (and (is-text bits) (> (count-items bits) 0) (<= (count-items bits) maximum-qubits)))
        (fail "oracle expects a text of 0 and 1, like \"101\""))
    (define qubit-count (count-items bits))
    (define marked 0)
    (define position 0)
    (while (< position qubit-count)
      (define character (get-character bits position))
      (if (not (or (= character "0") (= character "1"))) (fail "oracle reads only 0 and 1, got" character))
      (set marked (+ (* 2 marked) (if (= character "1") 1 0)))
      (set position (+ position 1)))
    (build-matrix
      (map-items
        (function (row)
          (map-items (function (column) (if (= row column) (if (= row marked) -1 1) 0))
                     (count-to (raise-two qubit-count))))
        (count-to (raise-two qubit-count))))))

(document 'diffusion "Quantum" "diffusion(n)" "Grover's diffusion: reflects the amplitudes about their average. 2|s><s| - I, with |s> all states at once."
  '(("n" "how many qubits"))
  "diffusion(2)")

(define math:diffusion
  (function (qubit-count)
    (expect-qubit-count "diffusion" qubit-count)
    (define size (raise-two qubit-count))
    (build-matrix
      (map-items
        (function (row)
          (map-items (function (column) (- (/ 2 size) (if (= row column) 1 0))) (count-to size)))
        (count-to size)))))

; ---- Circuits ----

(define named-gates
  (list (list "H" gate-h) (list "X" gate-x) (list "Y" gate-y) (list "Z" gate-z)
        (list "S" gate-s) (list "T" gate-t) (list "SWAP" gate-swap)))

(define is-same-matrix
  (function (left right) (= (equate left right) true)))

; If gate is (I 0; 0 G), returns G. Else nothing.
(define find-controlled-part
  (function (gate)
    (define size (count-matrix-rows gate))
    (if (< size 4) nothing
        (do
          (define half (/ size 2))
          (define rows (get-matrix-rows gate))
          (define expected-top
            (map-items (function (row) (join-lists row (make-row-of half 0))) (make-identity-rows half)))
          (if (not (is-same-matrix (build-matrix (take-items half rows)) (build-matrix expected-top))) nothing
              (do
                (define bottom (drop-items half rows))
                (if (has-item (function (row) (has-item (function (item) (not (= item 0))) (take-items half row))) bottom)
                    nothing
                    (build-matrix (map-items (function (row) (drop-items half row)) bottom)))))))))

; (label control-count): CNOT is ("X" 1), a matrix nobody named is ("U" 0).
(define describe-gate
  (function (gate)
    (define named (keep-items (function (pair) (is-same-matrix (get-second pair) gate)) named-gates))
    (if (not (is-empty named)) (list (first (first named)) 0)
        (do
          (define inner (find-controlled-part gate))
          (if (or (= inner nothing) (is-same-matrix inner (math:identity (count-matrix-rows inner))))
              (list "U" 0)
              (do
                (define found (describe-gate inner))
                (list (first found) (+ 1 (get-second found)))))))))

; [gate, qubit, ...] or ["label", gate, qubit, ...] -> (gate (qubit ...) label), the label
; nothing when the step has none.
(define read-circuit-step
  (function (step qubit-count)
    (define label nothing)
    (if (and (is-math-list step) (> (count-items step) 1) (is-text (get-second step)))
        (do (set label (get-second step))
            (set step (prepend '[] (rest (rest step))))))
    (if (not (and (is-math-list step) (>= (count-items step) 3)))
        (fail "circuit steps look like [H, 1], [CNOT, 1, 2] or [\"name\", gate, 1, 2], got" (format-math step)))
    (define gate (expect-gate "circuit" (get-second step)))
    (define positions (read-qubit-positions "circuit" (build-list (rest (rest step))) qubit-count))
    (check-gate-fits "circuit" gate positions)
    (list gate positions label)))

; circuit(n, steps...) or circuit(state, steps...) -> (start-state ((gate qubits) ...))
(define read-circuit
  (function (name arguments)
    (if (is-empty arguments) (fail "write" name "(2, [H, 1], [CNOT, 1, 2])"))
    (define start (first arguments))
    (define state
      (if (is-vector start) (expect-state name start)
          (build-list (build-basis-amplitudes 0 (expect-qubit-count name start)))))
    (define qubit-count (count-state-qubits state))
    (list state (map-items (function (step) (read-circuit-step step qubit-count)) (rest arguments)))))

; The state after each step, the start included.
(define run-circuit-steps
  (function (state steps)
    (define states (list state))
    (while (not (is-empty steps))
      (set state (apply-gate-to-state state (first (first steps)) (get-second (first steps))))
      (set states (prepend state states))
      (set steps (rest steps)))
    (reverse-items states)))

(document 'circuit_state "Quantum" "circuit_state(start, steps...)" "Runs gates on qubits and returns the state at the end."
  '(("start" "how many qubits, all at |0>, or a state")
   ("steps..." "[gate, qubits...], like [H, 1] or [CNOT, 1, 2]"))
  "circuit_state(2, [H, 1], [CNOT, 1, 2])")

(define math:circuit_state
  (function (arguments)
    (define circuit (read-circuit "circuit_state" arguments))
    (define states (run-circuit-steps (first circuit) (get-second circuit)))
    (get-item-at states (- (count-items states) 1))))

; ---- Pictures ----
; (quantum view qubit-count steps states): view is bloch, bars or circuit, each step is
; (label (qubit ...) control-count), each state a list of (real imaginary) formulas.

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
    (list 'quantum 'circuit (count-state-qubits (first circuit))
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
    (list 'quantum 'bloch (count-state-qubits state) '() (list (split-state state)))))

(document 'show_state "Quantum" "show_state(state)" "Draws the probability of each basis state, colored by its phase. t animates it."
  '(("state" "a vector of 2^n amplitudes"))
  "show_state(ket(\"+-\"))")

(define math:show_state
  (function (state)
    (expect-state "show_state" state)
    (list 'quantum 'bars (count-state-qubits state) '() (list (split-state state)))))
