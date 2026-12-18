; Digital modulation: bits become symbols (complex numbers), symbols become a wave on a carrier,
; and back.
;
;   bits = text_to_bits("Hi")
;   symbols = qam(bits, 16)            exact points: 3 - i, -1 + 3i...
;   wave = modulate(symbols, 32, 2)    32 samples per symbol, 2 carrier cycles per symbol
;   back = demodulate(add_noise(wave, 0.2), 32, 2)
;   constellation(back, symbols)       the received points over the ideal ones
;   bits_to_text(qam_bits(back, 16))   "Hi"
;
; Symbols keep exact values. The waves are numbers, computed in crates/circuits/src/modulation.rs.

(load "complex.lisp")

(define expect-bits
  (function (name bits)
    (if (not (is-math-list bits)) (fail name "expects a list of bits, like [1, 0, 1, 1], got" (format-math bits)))
    (map-items
      (function (bit) (if (not (or (= bit 0) (= bit 1))) (fail name "expects bits 0 and 1, got" (format-math bit))))
      (rest bits))
    (rest bits)))

; 2 -> 1, 16 -> 4. nothing when size is not a power of 2.
(define count-bits-of-size
  (function (size)
    (define count 0)
    (define power 1)
    (while (< power size)
      (set power (* power 2))
      (set count (+ count 1)))
    (if (= power size) count nothing)))

(define expect-order
  (function (name order allowed)
    (if (not (contains-item allowed order))
        (fail name "expects a size among" (join-with ", " (map-items format-value allowed)) ", got" (format-math order)))
    (count-bits-of-size order)))

; (1 0 1) -> 5
(define read-bits-value
  (function (bits) (fold-items (function (total bit) (+ (* 2 total) bit)) 0 bits)))

; 5, 3 -> (1 0 1)
(define write-bits-value
  (function (value count)
    (define bits '())
    (while (> count 0)
      (set bits (prepend (- value (* 2 (floor (/ value 2)))) bits))
      (set value (floor (/ value 2)))
      (set count (- count 1)))
    bits))

; Gray code: neighbours differ by one bit. The position of the label v.
(define read-gray-position
  (function (label)
    (define position 0)
    (while (> label 0)
      (set position (discrete-math 'xor position label))
      (set label (floor (/ label 2))))
    position))

; (1 0 1 1 0 0), 2 -> ((1 0) (1 1) (0 0)). Pads the end with zeros.
(define split-into-groups
  (function (bits size)
    (define groups '())
    (while (not (is-empty bits))
      (define group (take-items size bits))
      (while (< (count-items group) size) (set group (join-lists group (list 0))))
      (set groups (prepend group groups))
      (set bits (drop-items size bits)))
    (reverse-items groups)))

; ---- Bits ----

(document 'random_bits "Modulation" "random_bits(n, seed)" "n random bits. The same seed gives the same bits."
  '(("n" "how many")
   ("seed" "optional: a whole number"))
  "random_bits(8, 1)")

(define math:random_bits
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 1) (> count 2)) (fail "random_bits expects a count, like random_bits(16)"))
    (define n (first arguments))
    (if (not (and (is-integer n) (> n 0) (<= n 100000))) (fail "random_bits expects a count from 1 to 100000, got" (format-math n)))
    (define seed (if (= count 2) (get-second arguments) nothing))
    (if (not (or (= seed nothing) (is-integer seed))) (fail "random_bits expects a whole number seed, got" (format-math seed)))
    (circuit-function 'random-bits n (if (= seed nothing) -1 seed))))

(document 'text_to_bits "Modulation" "text_to_bits(text)" "The bits of a text, 8 per byte (UTF-8)."
  '(("text" "a text"))
  "text_to_bits(\"Hi\")")

(define math:text_to_bits
  (function (text)
    (if (not (is-text text)) (fail "text_to_bits expects a text, got" (format-math text)))
    (circuit-function 'text-to-bits text)))

(document 'bits_to_text "Modulation" "bits_to_text(bits)" "The text of bits, 8 per byte. Undoes text_to_bits."
  '(("bits" "a list of 0 and 1"))
  "bits_to_text(text_to_bits(\"Hi\"))")

(define math:bits_to_text
  (function (bits)
    (circuit-function 'bits-to-text (build-list (expect-bits "bits_to_text" bits)))))

(document 'bit_errors "Modulation" "bit_errors(sent, received)" "How many bits differ."
  '(("sent" "a list of bits")
   ("received" "a list of bits"))
  "bit_errors([1, 0, 1], [1, 1, 1])")

(define math:bit_errors
  (function (sent received)
    (define left (expect-bits "bit_errors" sent))
    (define right (expect-bits "bit_errors" received))
    (define errors (abs-difference (count-items left) (count-items right)))
    (while (and (not (is-empty left)) (not (is-empty right)))
      (if (not (= (first left) (first right))) (set errors (+ errors 1)))
      (set left (rest left))
      (set right (rest right)))
    errors))

(define abs-difference (function (a b) (if (> a b) (- a b) (- b a))))

; ---- Constellations ----

; The point of each label, from 0 to order - 1.
(define build-psk-points
  (function (order)
    ; QPSK sits on the diagonals: (1 + i)/sqrt(2) and its turns.
    (define offset (if (= order 4) (math:simplify (divide 'π 4)) 0))
    (map-items
      (function (label)
        (define angle (math:simplify (add offset (divide (multiply (multiply 2 'π) (read-gray-position label)) order))))
        (math:simplify (build-complex-number (math:cos angle) (math:sin angle))))
      (count-to order))))

; Square grids: the first half of a label's bits picks the column, the second half the row.
(define build-qam-points
  (function (order)
    (define half (/ (count-bits-of-size order) 2))
    (define side (raise-two-to half))
    (map-items
      (function (label)
        (define bits (write-bits-value label (* 2 half)))
        (define column (read-gray-position (read-bits-value (take-items half bits))))
        (define row (read-gray-position (read-bits-value (drop-items half bits))))
        (math:simplify (build-complex-number (- (* 2 column) (- side 1)) (- (* 2 row) (- side 1)))))
      (count-to order))))

(define raise-two-to
  (function (exponent)
    (define result 1)
    (while (> exponent 0) (set result (* 2 result)) (set exponent (- exponent 1)))
    result))

(define map-bits-to-points
  (function (name bits points bits-per-symbol)
    (build-list
      (map-items (function (group) (get-item-at points (read-bits-value group)))
                 (split-into-groups (expect-bits name bits) bits-per-symbol)))))

; The nearest point of each received symbol, as bits.
(define map-points-to-bits
  (function (name symbols points bits-per-symbol)
    (expect-symbols name symbols)
    (define labels
      (circuit-function 'nearest-points (split-symbols name symbols) (split-symbols name (build-list points))))
    (build-list
      (fold-items (function (found label) (join-lists found (write-bits-value label bits-per-symbol)))
                  '() (rest labels)))))

(define expect-symbols
  (function (name symbols)
    (if (not (and (is-math-list symbols) (not (is-empty (rest symbols)))))
        (fail name "expects a list of symbols, like qam(bits, 16), got" (format-math symbols)))
    symbols))

; ([] z ...) -> ([] ([] re im) ...), for the native side.
(define split-symbols
  (function (name symbols)
    (build-list (map-items (function (z) (build-list (expect-complex-parts name z))) (rest symbols)))))

(define psk-orders '(2 4 8 16))
(define qam-orders '(4 16 64 256))

(document 'psk "Modulation" "psk(bits, m)" "Phase shift keying: each group of log2(m) bits picks one of m points on the unit circle, in Gray code."
  '(("bits" "a list of 0 and 1")
   ("m" "2 (BPSK), 4 (QPSK), 8 or 16"))
  "psk([0, 0, 0, 1, 1, 1, 1, 0], 4)")

(define math:psk
  (function (bits order)
    (define bits-per-symbol (expect-order "psk" order psk-orders))
    (map-bits-to-points "psk" bits (build-psk-points order) bits-per-symbol)))

(document 'qam "Modulation" "qam(bits, m)" "Quadrature amplitude modulation: each group of log2(m) bits picks a point of a square grid, ±1, ±3..., in Gray code."
  '(("bits" "a list of 0 and 1")
   ("m" "4, 16, 64 or 256"))
  "qam([0, 0, 1, 1, 1, 0, 0, 1], 16)")

(define math:qam
  (function (bits order)
    (define bits-per-symbol (expect-order "qam" order qam-orders))
    (map-bits-to-points "qam" bits (build-qam-points order) bits-per-symbol)))

(document 'psk_bits "Modulation" "psk_bits(symbols, m)" "The bits of received symbols: each goes to the nearest point of psk."
  '(("symbols" "complex numbers, like demodulate(...)")
   ("m" "2, 4, 8 or 16"))
  "psk_bits([1 + 0.1i, -0.9i], 4)")

(define math:psk_bits
  (function (symbols order)
    (define bits-per-symbol (expect-order "psk_bits" order psk-orders))
    (map-points-to-bits "psk_bits" symbols (build-psk-points order) bits-per-symbol)))

(document 'qam_bits "Modulation" "qam_bits(symbols, m)" "The bits of received symbols: each goes to the nearest point of qam."
  '(("symbols" "complex numbers, like demodulate(...)")
   ("m" "4, 16, 64 or 256"))
  "qam_bits([3.1 - 0.8i], 16)")

(define math:qam_bits
  (function (symbols order)
    (define bits-per-symbol (expect-order "qam_bits" order qam-orders))
    (map-points-to-bits "qam_bits" symbols (build-qam-points order) bits-per-symbol)))

; ---- Waves ----

(define expect-samples-per-symbol
  (function (name count)
    (if (not (and (is-integer count) (>= count 2) (<= count 1024)))
        (fail name "expects from 2 to 1024 samples per symbol, got" (format-math count)))
    count))

(define expect-cycles
  (function (name cycles)
    (if (not (and (is-integer cycles) (>= cycles 0)))
        (fail name "expects a whole number of carrier cycles per symbol, got" (format-math cycles)))
    cycles))

(document 'modulate "Modulation" "modulate(symbols, samples, cycles)" "Puts symbols on a carrier: re(z)*cos - im(z)*sin, samples numbers per symbol. 0 cycles gives the baseband I."
  '(("symbols" "complex numbers, like qam(bits, 16)")
   ("samples" "samples per symbol, like 32")
   ("cycles" "carrier cycles per symbol, like 2"))
  "modulate(psk([0, 1, 1, 0], 4), 16, 2)")

(define math:modulate
  (function (symbols samples cycles)
    (expect-symbols "modulate" symbols)
    (circuit-function 'modulate (split-symbols "modulate" symbols)
      (expect-samples-per-symbol "modulate" samples) (expect-cycles "modulate" cycles))))

(document 'demodulate "Modulation" "demodulate(signal, samples, cycles)" "The symbols of a modulated signal: it multiplies by the carrier and averages over each symbol."
  '(("signal" "a list of numbers, like modulate(...)")
   ("samples" "samples per symbol")
   ("cycles" "carrier cycles per symbol, at least 1"))
  "demodulate(modulate(qam([1, 0, 1, 1], 16), 16, 2), 16, 2)")

(define math:demodulate
  (function (signal samples cycles)
    (circuit-function 'demodulate (expect-real-signal "demodulate" signal)
      (expect-samples-per-symbol "demodulate" samples) (expect-cycles "demodulate" cycles))))

(document 'add_noise "Modulation" "add_noise(signal, sigma, seed)" "Adds Gaussian noise of standard deviation sigma to each number, or to the real and imaginary parts of symbols."
  '(("signal" "a list of numbers or complex numbers")
   ("sigma" "how strong, like 0.1")
   ("seed" "optional: the same seed gives the same noise"))
  "add_noise([1, 1, 1], 0.1)")

(define math:add_noise
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 2) (> count 3)) (fail "add_noise expects a signal and a sigma, like add_noise(wave, 0.1)"))
    (define signal (expect-symbols "add_noise" (first arguments)))
    (define sigma (get-second arguments))
    (if (not (and (is-number sigma) (>= sigma 0))) (fail "add_noise expects a sigma of 0 or more, got" (format-math sigma)))
    (define seed (if (= count 3) (get-third arguments) -1))
    (if (not (is-integer seed)) (fail "add_noise expects a whole number seed, got" (format-math seed)))
    (circuit-function 'add-noise (split-symbols "add_noise" signal) sigma seed)))

(document 'constellation "Modulation" "constellation(symbols...)" "Draws symbols as points of the complex plane: I across, Q up. A second list shows on top, like the ideal points."
  '(("symbols..." "one or two lists of complex numbers"))
  "constellation(qam(random_bits(64), 16))")

(define math:constellation
  (function (arguments)
    (if (or (< (count-items arguments) 1) (> (count-items arguments) 2))
        (fail "constellation expects one or two lists of symbols"))
    (define picture
      (list 'constellation
        (build-list (map-items (function (symbols) (split-symbols "constellation" (expect-symbols "constellation" symbols))) arguments))))
    (signal-describe-media picture)
    picture))

(document 'eye "Modulation" "eye(signal, samples)" "The eye diagram of a signal: every 2 symbols drawn on top of each other. A wide open eye reads well."
  '(("signal" "a list of numbers")
   ("samples" "samples per symbol"))
  "eye(modulate(psk(random_bits(64), 2), 16, 0), 16)")

(define math:eye
  (function (signal samples)
    (expect-samples-per-symbol "eye" samples)
    (build-signal-scope (list signal samples) '() 1)))

(document 'simulate "Circuits" "simulate(circuit, duration, rate)" "The probes of a circuit from switch-on, as lists of numbers: rate samples per second. Feeds demodulate."
  '(("circuit" "made by schematic(...), with probes")
   ("duration" "in seconds")
   ("rate" "samples per second"))
  "simulate(schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 1e-6), probe(\"out\")), 5e-3, 1e3)")

(define math:simulate
  (function (circuit duration rate)
    (expect-circuit "simulate" circuit)
    (expect-wave-number "simulate" "the duration" duration)
    (expect-frequency "simulate" rate)
    (circuit-function 'simulate circuit duration rate)))
