; bode(...): the frequency response of systems, as magnitude in dB and phase in degrees against
; frequency in Hz, on a log axis. The page draws it (webui/src/circuits/bode_view.ts).
;
; A system is one of:
;   a formula of one unknown, H(s)          analog, read at s = i*2*pi*f
;   a circuit and a node: bode(rc, "out")   its transfer(rc, "out"), drawn beside the schematic
;   a digital filter [b, a, rate]           like butter(...) returns, read at z = exp(i*2*pi*f/rate)
;
; Each system becomes four real formulas of one frequency variable: the real and imaginary parts
; of its numerator and denominator. floats-map computes them at every frequency at once.
;
;   (picture (json-object "kind" "bode" "schematic" ... "systems" (system...) "text" ...))
;   system: (json-object "label" text "frequencies" floats "magnitude" floats "phase" floats
;            "corners" (Hz...))

(load "circuit_pictures.lisp")

(define bode-point-count 400)
(define radians-to-degrees 57.29577951308232)
; 20*log10(|N/D|) is 10/ln(10) times ln(|N|^2/|D|^2).
(define decibels-per-natural-log 4.342944819032518)
(define two-pi 6.283185307179586)

; ---- Reading the systems ----

(define is-digital-filter
  (function (value)
    (and (is-call-to '[] value) (= (count-items value) 4)
         (is-call-to '[] (get-second value)) (is-call-to '[] (get-third value))
         (is-number (get-item-at value 3)))))

; (kind label numerator denominator): numerator and denominator are lisp lists of real numbers,
; from the power 0 up. Analog powers are of s, digital ones of z^-1.
(define read-analog-system
  (function (formula label)
    (define unknowns (list-variables formula))
    (if (> (count-items unknowns) 1)
        (fail "bode needs a formula of one unknown, like 1/(s + 1). This one has"
              (format-math (build-list unknowns))))
    (define s (if (is-empty unknowns) 's (first unknowns)))
    (define parts (get-list-items (math:split_fraction (math:simplify formula))))
    (define read-coefficients
      (function (polynomial)
        (define coefficients (list-polynomial-coefficients polynomial s))
        (if (= coefficients nothing)
            (fail "bode needs a fraction of polynomials of" (format-math s) ", got" (format-math formula)))
        (map-items
          (function (c)
            (define value (evaluate-to-number (math:simplify c)))
            (if (not (is-number value))
                (fail "bode needs real numbers in front of the powers of" (format-math s) ", got" (format-math c)))
            value)
          coefficients)))
    (list 'analog label (read-coefficients (first parts)) (read-coefficients (get-second parts)))))

(define read-digital-system
  (function (value)
    (define read-numbers
      (function (items)
        (map-items
          (function (item)
            (define number (evaluate-to-number item))
            (if (not (is-number number)) (fail "bode needs numbers in a filter [b, a, rate], got" (format-math item)))
            number)
          (get-list-items items))))
    (define rate (get-item-at value 3))
    (if (not (> rate 0)) (fail "bode needs a positive rate in [b, a, rate], got" (format-math rate)))
    (define order (- (count-items (get-list-items (get-third value))) 1))
    (list 'digital (join-texts "order " (format-value order) " filter at " (format-engineering rate "Hz"))
          (read-numbers (get-second value)) (read-numbers (get-third value)) rate)))

(define system-kind first)
(define system-label get-second)
(define system-numerator get-third)
(define system-denominator (function (system) (get-item-at system 3)))
(define system-rate (function (system) (get-item-at system 4)))

; ---- The response ----

; The real and imaginary parts of the polynomial at s = i*w, as formulas of w for floats-map.
; i^k cycles through 1, i, -1, -i.
(define build-analog-parts
  (function (coefficients)
    (define real '(+ 0))
    (define imaginary '(+ 0))
    (define power 0)
    (while (not (is-empty coefficients))
      (define term (list '* (first coefficients) (list '^ 'w power)))
      (define turn (- power (* 4 (floor (/ power 4)))))
      (if (= turn 0) (set real (join-lists real (list term))))
      (if (= turn 1) (set imaginary (join-lists imaginary (list term))))
      (if (= turn 2) (set real (join-lists real (list (list '* -1 term)))))
      (if (= turn 3) (set imaginary (join-lists imaginary (list (list '* -1 term)))))
      (set power (+ power 1))
      (set coefficients (rest coefficients)))
    (list real imaginary)))

; The polynomial of z^-1 at z = exp(i*w): sum of c[k]*(cos(k*w) - i*sin(k*w)).
(define build-digital-parts
  (function (coefficients)
    (define real '(+ 0))
    (define imaginary '(+ 0))
    (define power 0)
    (while (not (is-empty coefficients))
      (set real (join-lists real (list (list '* (first coefficients) (list 'cos (list '* power 'w))))))
      (set imaginary (join-lists imaginary (list (list '* (- 0 (first coefficients)) (list 'sin (list '* power 'w))))))
      (set power (+ power 1))
      (set coefficients (rest coefficients)))
    (list real imaginary)))

; frequencies -> (magnitude phase), as floats.
(define compute-system-response
  (function (system frequencies)
    (define digital (= (system-kind system) 'digital))
    (define scale (if digital (/ two-pi (system-rate system)) two-pi))
    (define ws (floats-multiply frequencies scale))
    (define build-parts (if digital build-digital-parts build-analog-parts))
    (define evaluate (function (formula) (floats-map formula 'w ws)))
    (define top (build-parts (system-numerator system)))
    (define bottom (build-parts (system-denominator system)))
    (define nr (evaluate (first top)))
    (define ni (evaluate (get-second top)))
    (define dr (evaluate (first bottom)))
    (define di (evaluate (get-second bottom)))
    (define names '(nr ni dr di))
    (list
      (floats-map (list '* decibels-per-natural-log
                        '(ln (* (+ (^ nr 2) (^ ni 2)) (^ (+ (^ dr 2) (^ di 2)) -1))))
                  names nr ni dr di)
      (unwrap-degrees
        (floats-map (list '* radians-to-degrees '(+ (atan2 ni nr) (* -1 (atan2 di dr))))
                    names nr ni dr di)))))

; Removes the jumps of 360 degrees that atan2 makes, and starts between -180 and 180.
(define unwrap-degrees
  (function (phases)
    (define count (floats-count phases))
    (define result '())
    (define previous 0)
    (define index 0)
    (while (< index count)
      (define phase (floats-get phases index))
      (define turns (round-to-integer (/ (- previous phase) 360)))
      (set phase (+ phase (* 360 turns)))
      (set result (prepend phase result))
      (set previous phase)
      (set index (+ index 1)))
    (floats (build-list (reverse-items result)))))

; ---- Frequencies ----

; The roots of a polynomial given from the power 0 up, as (real imaginary) pairs of numbers.
(define find-polynomial-roots
  (function (coefficients)
    (if (< (count-items coefficients) 2) '()
        (map-items clean-root-noise
          (polynomial-roots (reverse-items coefficients) (map-items (function (c) 0) coefficients))))))

; Double roots come out a little apart: -1 +- 0.000000006*i. Parts under a millionth of the
; root's size become 0.
(define clean-root-noise
  (function (root)
    (define size (+ (take-absolute-value (first root)) (take-absolute-value (get-second root))))
    (define tiny (* size (/ 1 1000000)))
    (list (if (< (take-absolute-value (first root)) tiny) 0 (first root))
          (if (< (take-absolute-value (get-second root)) tiny) 0 (get-second root)))))

; (zeros poles): analog ones in the s-plane, digital ones in the z-plane. A polynomial of z^-1,
; b0 + b1*z^-1 + ..., has the roots of b0*z^n + b1*z^(n-1) + ...: the same list, read highest first.
(define find-system-roots
  (function (system)
    (if (= (system-kind system) 'digital)
        (list (find-polynomial-roots (reverse-items (system-numerator system)))
              (find-polynomial-roots (reverse-items (system-denominator system))))
        (list (find-polynomial-roots (system-numerator system))
              (find-polynomial-roots (system-denominator system))))))

(define measure-root-size
  (function (root)
    (floats-get (floats-map '(sqrt (+ (^ x 2) (^ y 2))) '(x y) (floats (first root)) (floats (get-second root))) 0)))

; The frequencies in Hz of the poles and zeros of an analog system, without 0.
(define find-corner-frequencies
  (function (system)
    (if (= (system-kind system) 'digital) '()
        (do
          (define roots (find-system-roots system))
          (define sizes
            (keep-items (function (size) (> size (/ 1 1000000000000)))
                        (map-items (function (root) (/ (measure-root-size root) two-pi))
                                   (join-lists (first roots) (get-second roots)))))
          ; A double pole, or a pair of complex poles, is one corner.
          (fold-items
            (function (kept size)
              (if (has-item (function (other) (< (take-absolute-value (- other size)) (* size (/ 1 1000000)))) kept)
                  kept
                  (join-lists kept (list size))))
            '()
            (sort-items < sizes))))))

; The whole power of ten at or below a positive number.
(define find-decade-below
  (function (number)
    (define decade 0)
    (while (>= number 10) (set number (/ number 10)) (set decade (+ decade 1)))
    (while (< number 1) (set number (* number 10)) (set decade (- decade 1)))
    decade))

; (low high), as powers of ten. Two decades around the corners; a digital filter goes up to half
; its rate, where its response repeats.
(define choose-decades
  (function (systems)
    (define low nothing)
    (define high nothing)
    (define include
      (function (low-decade high-decade)
        (if (or (= low nothing) (< low-decade low)) (set low low-decade))
        (if (or (= high nothing) (> high-decade high)) (set high high-decade))))
    (map-items
      (function (system)
        (if (= (system-kind system) 'digital)
            (do (define top (find-decade-below (/ (system-rate system) 2)))
                (include (- top 3) (+ top 1)))
            (map-items (function (corner) (do (define decade (find-decade-below corner))
                                              (include (- decade 2) (+ decade 3))))
                       (find-corner-frequencies system))))
      systems)
    (if (= low nothing) (list -1 3) (list low high))))

; bode-point-count frequencies from 10^low to 10^high Hz, evenly spaced on a log axis.
(define build-log-frequencies
  (function (low high)
    (floats-map '(^ 10 x) 'x
      (floats-range low (/ (- high low) (- bode-point-count 1)) bode-point-count))))

; A digital filter stops at half its rate.
(define keep-below-nyquist
  (function (system frequencies)
    (if (not (= (system-kind system) 'digital)) frequencies
        (do
          (define nyquist (/ (system-rate system) 2))
          (define kept '())
          (define index 0)
          (while (< index (floats-count frequencies))
            (define f (floats-get frequencies index))
            (if (<= f nyquist) (set kept (prepend f kept)))
            (set index (+ index 1)))
          (floats (build-list (reverse-items kept)))))))

; ---- bode ----

(document 'bode "Signal" "bode(systems..., low, high)" "The Bode plot: gain in dB and phase in degrees against frequency in Hz, on a log axis. Circuits and digital filters on the same axes."
  '(("systems..." "formulas H(s) like 1/(s + 1), a circuit and its output node like rc, \"out\", or digital filters [b, a, rate] like butter(...) makes")
   ("low, high" "optional: the frequency range in Hz. Otherwise two decades around the corners"))
  "unknown s; bode(1/(s/100 + 1), 1/(s^2/10000 + s/100 + 1))")

(define math:bode (function (arguments) (build-bode-picture arguments "bode")))

(document 'pzmap "Signal" "pzmap(systems...)" "The poles (x) and zeros (o) of systems: in the s-plane for H(s) and circuits, in the z-plane with its unit circle for digital filters. The Bode plot is one click away."
  '(("systems..." "like bode: formulas H(s), a circuit and its output node, or digital filters [b, a, rate]"))
  "unknown s; pzmap((s + 1)/(s^2 + s + 4))")

(define math:pzmap (function (arguments) (build-bode-picture arguments "pz")))

; view: "bode" or "pz", what the page shows first.
(define build-bode-picture
  (function (arguments view)
    (define systems '())
    (define circuit nothing)
    (while (and (not (is-empty arguments)) (not (is-number (first arguments))))
      (define item (first arguments))
      (if (is-call-to 'schematic item)
          (do
            (if (or (is-empty (rest arguments)) (not (is-text (get-second arguments))))
                (fail "bode needs the output node after a circuit, like bode(rc, \"out\")"))
            (if (= circuit nothing) (set circuit item))
            (define node (get-second arguments))
            (set systems (prepend (read-analog-system (math:transfer (list item node)) (join-texts "H(s) at " node))
                                  systems))
            (set arguments (rest (rest arguments))))
          (do
            (set systems
              (prepend (if (is-digital-filter item) (read-digital-system item) (read-analog-system item (format-math item)))
                       systems))
            (set arguments (rest arguments)))))
    (set systems (reverse-items systems))
    (if (is-empty systems) (fail "write what to draw, like bode(1/(s + 1)) or bode(rc, \"out\")"))
    (if (> (count-items systems) 8) (fail "bode draws up to 8 systems at once"))
    (define decades
      (if (is-empty arguments) (choose-decades systems)
      (if (and (= (count-items arguments) 2) (are-numbers (first arguments) (get-second arguments))
               (> (first arguments) 0) (> (get-second arguments) (first arguments)))
          (list (log-ten (first arguments)) (log-ten (get-second arguments)))
          (fail "write the range in Hz after the systems, like bode(1/(s + 1), 1, 1000)"))))
    (define frequencies (build-log-frequencies (first decades) (get-second decades)))
    (define described
      (map-items
        (function (system)
          (define kept (keep-below-nyquist system frequencies))
          (define response (compute-system-response system kept))
          (define roots (find-system-roots system))
          (list 'json-object "label" (system-label system) "frequencies" kept
                "magnitude" (first response) "phase" (get-second response)
                "corners" (find-corner-frequencies system)
                "plane" (if (= (system-kind system) 'digital) "z" "s")
                "zeros" (first roots) "poles" (get-second roots)))
        systems))
    (list 'picture
      (list 'json-object "kind" "bode" "view" view
            "schematic" (if (= circuit nothing) nothing (get-second (build-schematic-picture circuit)))
            "systems" described
            "text" (if (= view "pz") (describe-roots-text systems) (describe-bode-text systems described))))))

; "pzmap, in lunarsolve --web: 1/(s + 1): poles -1"
(define describe-roots-text
  (function (systems)
    (define describe-roots
      (function (roots)
        (if (is-empty roots) "none"
            (join-with ", " (map-items (function (root) (format-math (approximate-formula (build-complex-number (first root) (get-second root)) 6))) roots)))))
    (join-texts "pzmap, in lunarsolve --web: "
      (join-with "; "
        (map-items
          (function (system)
            (define roots (find-system-roots system))
            (join-texts (system-label system) ": zeros " (describe-roots (first roots)) ", poles " (describe-roots (get-second roots))))
          systems)))))

; log10 of a positive number, as a float number.
(define log-ten
  (function (number) (floats-get (floats-map '(* 0.4342944819032518 (ln x)) 'x (floats number)) 0)))

; "bode, in lunarsolve --web: 500/(s + 500): 0 to -60 dB, corners 79.58 Hz"
(define describe-bode-text
  (function (systems described)
    (join-texts "bode, in lunarsolve --web: "
      (join-with "; "
        (map-items
          (function (entry)
            (define magnitude (get-item-at entry 6))
            (define corners (get-item-at entry 10))
            (join-texts (get-item-at entry 2) ": "
                        (format-decimal-places (floats-max magnitude) 1 true) " to "
                        (format-decimal-places (floats-min magnitude) 1 true) " dB"
                        (if (is-empty corners) ""
                            (join-texts ", corners " (join-with ", " (map-items (function (c) (format-engineering c "Hz")) corners))))))
          described)))))

; ---- Poles and zeros, exact ----

; (numerator denominator unknown) of a fraction of polynomials of one unknown.
(define split-system-fraction
  (function (name formula)
    (define unknowns (list-variables formula))
    (if (not (= (count-items unknowns) 1))
        (fail name "needs a formula of one unknown, like 1/(s + 1)"))
    (define parts (get-list-items (math:split_fraction (math:simplify formula))))
    (list (first parts) (get-second parts) (first unknowns))))

(document 'poles "Signal" "poles(H)" "The values of s where H(s) is infinite: the roots of its denominator, exact when solve finds them."
  '(("H" "a fraction of polynomials of one unknown, like transfer(rc, \"out\")"))
  "unknown s; poles(1/(s^2 + 3s + 2))")

(define math:poles
  (function (formula)
    (define parts (split-system-fraction "poles" formula))
    (build-list (solve-formula (get-second parts) (get-third parts)))))

; zeros(rows, columns) stays the matrix of zeros of matrices.lisp.
(define build-zero-matrix math:zeros)

(document 'zeros "Matrices" "zeros(rows, columns) or zeros(H)" "A matrix of zeros. With one formula H(s): the values of s where H(s) is 0, the roots of its numerator."
  '(("rows, columns" "the size of the matrix")
   ("H" "or a fraction of polynomials of one unknown"))
  "zeros(2, 3)")

(define math:zeros
  (function (arguments)
    (if (= (count-items arguments) 2) (build-zero-matrix (first arguments) (get-second arguments))
    (if (= (count-items arguments) 1)
        (do
          (define parts (split-system-fraction "zeros" (first arguments)))
          (build-list (solve-formula (first parts) (get-third parts))))
        (fail "write zeros(rows, columns) for a matrix, or zeros(H) for the roots of a numerator")))))
