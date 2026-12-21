; Diodes and transistors for circuits.lisp: the parts, and the currents they let through.
;
;   rectifier = schematic(
;     voltage_source("in", 0, sine(10, 50)), diode("in", "out"),
;     resistor("out", 0, 1e3), capacitor("out", 0, 100e-6), probe("in"), probe("out"))
;
; In a (part kind plus minus value control):
;   diode, led, zener   anode, cathode, the voltage it is named by
;   npn, pnp            collector, emitter, the current gain, base
;   nmos, pmos          drain, source, (threshold strength), gate
;
; The models are the simple ones of textbooks: the Shockley diode, the Ebers-Moll transistor and
; the square-law MOSFET. They have no capacitance, no Early effect and no body diode.
; crates/kernels/src/nonlinear_system.rs adds their currents to the node equations as branches.

; kT/q at 27 °C: e times the current for each of these volts on a junction.
(define thermal-voltage (/ 25852 1000000))
; A junction's voltage is told at this current: 0.7 V at 10 mA.
(define junction-current (/ 1 100))
(define junction-voltage (/ 7 10))
; The gain of a bipolar transistor when its collector and emitter are swapped.
(define reverse-gain 1)

(define semiconductor-kinds '(diode led zener npn pnp nmos pmos))
(define is-semiconductor-kind (function (kind) (contains-item semiconductor-kinds kind)))

(define build-transistor
  (function (kind name plus control minus value)
    (join-lists (build-part kind name plus minus value) (list (read-node-name name control)))))

; The optional numbers after the nodes of a part, or their defaults.
(define read-part-options
  (function (name arguments node-count defaults example)
    (define count (count-items arguments))
    (if (or (< count node-count) (> count (+ node-count (count-items defaults))))
        (fail name "expects" (format-value node-count) "nodes, like" example))
    (define position node-count)
    (map-items
      (function (default)
        (define value (if (< position count) (expect-part-value name (get-item-at arguments position)) default))
        (set position (+ position 1))
        value)
      defaults)))

(document 'diode "Circuits" "diode(anode, cathode, volts)" "Lets current through from anode to cathode only."
  '(("anode, cathode" "the nodes: current flows from the first to the second")
   ("volts" "optional: the voltage across it at 10 mA, 0.7 by default. 0.3 for a Schottky diode"))
  "diode(\"in\", \"out\")")

(define math:diode
  (function (arguments)
    (define options (read-part-options "diode" arguments 2 (list junction-voltage) "diode(\"in\", \"out\")"))
    (build-part 'diode "diode" (first arguments) (get-second arguments) (first options))))

(document 'led "Circuits" "led(anode, cathode, volts)" "A diode that gives light. It needs a resistor in series."
  '(("anode, cathode" "the nodes: current flows from the first to the second")
   ("volts" "optional: the voltage across it at 10 mA, 2 by default (red). About 3 for blue and white"))
  "led(\"a\", \"gnd\", 2)")

(define math:led
  (function (arguments)
    (define options (read-part-options "led" arguments 2 (list 2) "led(\"a\", \"gnd\")"))
    (build-part 'led "led" (first arguments) (get-second arguments) (first options))))

(document 'zener "Circuits" "zener(anode, cathode, volts)" "A diode that also conducts backwards above a voltage, which it holds. The cathode goes on the positive side."
  '(("anode, cathode" "the nodes")
   ("volts" "the voltage it holds backwards, at 10 mA"))
  "zener(\"gnd\", \"out\", 5.1)")

(define math:zener
  (function (anode cathode volts)
    (build-part 'zener "zener" anode cathode (expect-part-value "zener" volts))))

(define gain-help '("gain" "optional: the collector current over the base current, 100 by default"))

(document 'npn "Circuits" "npn(collector, base, emitter, gain)" "An NPN transistor: a small current into the base lets a large one through from collector to emitter."
  (list '("collector, base, emitter" "the nodes") gain-help)
  "npn(\"c\", \"b\", \"gnd\")")

(define math:npn
  (function (arguments)
    (define options (read-part-options "npn" arguments 3 '(100) "npn(\"c\", \"b\", \"gnd\")"))
    (build-transistor 'npn "npn" (first arguments) (get-second arguments) (get-third arguments) (first options))))

(document 'pnp "Circuits" "pnp(collector, base, emitter, gain)" "A PNP transistor: a small current out of the base lets a large one through from emitter to collector. The emitter goes on the positive side."
  (list '("collector, base, emitter" "the nodes") gain-help)
  "pnp(\"out\", \"b\", \"vcc\")")

(define math:pnp
  (function (arguments)
    (define options (read-part-options "pnp" arguments 3 '(100) "pnp(\"out\", \"b\", \"vcc\")"))
    (build-transistor 'pnp "pnp" (first arguments) (get-second arguments) (get-third arguments) (first options))))

(define strength-help
  '("strength" "optional: K in amperes per square volt, 0.1 by default. Saturated, the current is K/2*(gate volts - threshold)^2"))

(document 'nmos "Circuits" "nmos(drain, gate, source, threshold, strength)" "An N-channel MOSFET: conducts from drain to source when the gate is above the source by more than the threshold."
  (list '("drain, gate, source" "the nodes") '("threshold" "optional: in volts, 2 by default") strength-help)
  "nmos(\"d\", \"g\", \"gnd\")")

(define math:nmos
  (function (arguments)
    (define options (read-part-options "nmos" arguments 3 (list 2 (/ 1 10)) "nmos(\"d\", \"g\", \"gnd\")"))
    (build-transistor 'nmos "nmos" (first arguments) (get-second arguments) (get-third arguments) options)))

(document 'pmos "Circuits" "pmos(drain, gate, source, threshold, strength)" "A P-channel MOSFET: conducts from source to drain when the gate is below the source by more than the threshold. The source goes on the positive side."
  (list '("drain, gate, source" "the nodes") '("threshold" "optional: in volts, 2 by default, above 0") strength-help)
  "pmos(\"out\", \"g\", \"vdd\")")

(define math:pmos
  (function (arguments)
    (define options (read-part-options "pmos" arguments 3 (list 2 (/ 1 10)) "pmos(\"out\", \"g\", \"vdd\")"))
    (build-transistor 'pmos "pmos" (first arguments) (get-second arguments) (get-third arguments) options)))

; ---- Their currents, as branches of the nonlinear kernel ----

; A branch is (from to plus minus flow slope knee width): flow and slope are formulas of v, the
; voltage of plus - minus.

; A current that grows e times for each thermal voltage, and is `amperes` at `volts`.
(define build-junction-branch
  (function (from to plus minus amperes volts)
    (define grown (list '* amperes (list 'exp (list '* (/ 1 thermal-voltage) (list '+ 'v (- 0 volts))))))
    (define backwards (evaluate-to-number (list '* -1 amperes (list 'exp (- 0 (/ volts thermal-voltage))))))
    (list (- from 1) (- to 1) (- plus 1) (- minus 1)
          (list '+ grown backwards) (list '* (/ 1 thermal-voltage) grown) volts thermal-voltage)))

; scale*(v - threshold)^2 above the threshold, nothing below.
(define build-square-branch
  (function (from to plus minus scale threshold)
    (define shifted (list '+ 'v (- 0 threshold)))
    (define above (list '* 1/2 (list '+ shifted (list 'abs shifted))))
    (list (- from 1) (- to 1) (- plus 1) (- minus 1)
          (list '* scale (list '^ above 2)) (list '* 2 scale above) nothing nothing)))

; Node n of a netlist is the unknown n - 1, and the ground is -1, as the kernel wants.
(define build-part-branches
  (function (part)
    (define kind (first part))
    (define plus (get-third part))
    (define minus (get-item-at part 3))
    (define amount (get-item-at part 4))
    (define control (if (> (count-items part) 5) (get-item-at part 5) nothing))
    (if (or (= kind 'diode) (= kind 'led))
        (list (build-junction-branch plus minus plus minus junction-current amount))
    (if (= kind 'zener)
        (list (build-junction-branch plus minus plus minus junction-current junction-voltage)
              (build-junction-branch minus plus minus plus junction-current amount))
    (if (= kind 'npn) (build-bipolar-branches plus control minus amount false)
    (if (= kind 'pnp) (build-bipolar-branches plus control minus amount true)
    (if (= kind 'nmos) (build-mosfet-branches plus control minus amount false)
    (if (= kind 'pmos) (build-mosfet-branches plus control minus amount true)
        '()))))))))

; Ebers-Moll: each junction's voltage carries a current between collector and emitter, and 1/gain
; of it through the base. A PNP is the same with every current and voltage turned around.
(define build-bipolar-branches
  (function (collector base emitter gain is-turned)
    (define build-branch
      (function (from to junction amperes)
        (if is-turned
            (build-junction-branch to from junction base amperes junction-voltage)
            (build-junction-branch from to base junction amperes junction-voltage))))
    (list (build-branch collector emitter emitter junction-current)
          (build-branch emitter collector collector junction-current)
          (build-branch base emitter emitter (/ junction-current gain))
          (build-branch base collector collector (/ junction-current reverse-gain)))))

; K/2*(Vgs - Vt)^2 from drain to source, less K/2*(Vgd - Vt)^2: together, the usual triode and
; saturation formulas, and the same device with drain and source swapped.
(define build-mosfet-branches
  (function (drain gate source amount is-turned)
    (define half-strength (/ (get-second amount) 2))
    (define build-branch
      (function (from to end)
        (if is-turned
            (build-square-branch to from end gate half-strength (first amount))
            (build-square-branch from to gate end half-strength (first amount)))))
    (list (build-branch drain source source) (build-branch source drain drain))))

; The branches of the diodes and transistors, and of the op-amps with rails (circuit_parts.lisp).
(define list-netlist-branches
  (function (netlist)
    (define unknowns (list-own-current-unknowns netlist))
    (define index -1)
    (fold-items
      (function (found part)
        (set index (+ index 1))
        (join-lists found
          (if (and (= (first part) 'opamp) (not (= (get-item-at part 4) nothing)))
              (list (build-opamp-branch part (get-item-at unknowns index)))
              (build-part-branches part))))
      '() (netlist-parts netlist))))
