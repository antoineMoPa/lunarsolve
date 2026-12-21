; Electric circuits: parts between named nodes, drawn as a schematic and simulated for a scope.
;
;   rc = schematic(
;     voltage_source("in", "gnd", square(5, 100)),
;     resistor("in", "out", 1e3),
;     capacitor("out", "gnd", 2e-6),
;     probe("in"), probe("out"))
;   scope(rc, 0.05)              the probes on an oscilloscope: from switch-on, and steady
;   transfer(rc, "out")          the exact transfer function H(s) from the first source
;
;
; Nodes are texts. "gnd" (or 0) is the ground. circuit_equations.lisp writes the node equations,
; which the generic system kernels solve; circuit_pictures.lisp draws schematics and scopes.
;
;   (part kind plus minus value)       kind: resistor capacitor inductor voltage_source current_source
;   (part capacitor plus minus farads volts)   a capacitor charged at the start
;   (part kind plus minus value control)   transistors; semiconductors.lisp has them, and the diodes
;   op-amps, switches, current probes and transformers: circuit_parts.lisp
;   (probe plus minus label)
;   (wave kind ...)                    a source that changes with time
;   (schematic item ...)               parts and probes
;
; scope(...) and constellation(...) give (picture data) at once. A schematic, a part, a probe or a
; wave stays data, and draws itself when a program shows it.

(load "library.lisp")

(define ground-name "gnd")

; 0 and "0" are the ground too.
(define read-node-name
  (function (name node)
    (if (or (= node 0) (= node "0") (= node ground-name)) ground-name
    (if (is-text node) node
    (if (is-integer node) (format-value node)
        (fail name "expects nodes as texts like \"in\", or 0 for the ground, got" (format-math node)))))))

; Positive numbers, or formulas of numbers like 1/(2*pi*50).
(define expect-part-value
  (function (name value)
    (if (and (is-number value) (<= value 0))
        (fail name "expects a value above 0, got" (format-math value)))
    (if (not (or (is-number value) (and (is-formula value) (is-empty (list-variables value)))))
        (fail name "expects a number, got" (format-math value)))
    value))

(define build-part
  (function (kind name plus minus value)
    (define plus-node (read-node-name name plus))
    (define minus-node (read-node-name name minus))
    (if (= plus-node minus-node) (fail name "connects" plus-node "to itself"))
    (list 'part kind plus-node minus-node value)))

(document 'resistor "Circuits" "resistor(a, b, ohms)" "A resistor between the nodes a and b."
  '(("a, b" "the nodes, texts like \"in\". \"gnd\" or 0 is the ground")
   ("ohms" "the resistance, like 1e3"))
  "resistor(\"in\", \"out\", 1e3)")

(define math:resistor
  (function (plus minus ohms)
    (build-part 'resistor "resistor" plus minus (expect-part-value "resistor" ohms))))

(document 'capacitor "Circuits" "capacitor(a, b, farads, volts)" "A capacitor between the nodes a and b."
  '(("a, b" "the nodes")
   ("farads" "the capacitance, like 1e-6")
   ("volts" "optional: the voltage of a above b at the start. 0 by default"))
  "capacitor(\"out\", \"gnd\", 1e-6, 5)")

(define math:capacitor
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 3) (> count 4)) (fail "capacitor expects 2 nodes and farads, like capacitor(\"out\", 0, 1e-6)"))
    (define part
      (build-part 'capacitor "capacitor" (first arguments) (get-second arguments)
                  (expect-part-value "capacitor" (get-third arguments))))
    (if (= count 4)
        (join-lists part (list (expect-wave-number "capacitor" "the start volts" (get-item-at arguments 3))))
        part)))

(document 'inductor "Circuits" "inductor(a, b, henries)" "An inductor (a coil) between the nodes a and b."
  '(("a, b" "the nodes")
   ("henries" "the inductance, like 10e-3"))
  "inductor(\"a\", \"b\", 10e-3)")

(define math:inductor
  (function (plus minus henries)
    (build-part 'inductor "inductor" plus minus (expect-part-value "inductor" henries))))

(define expect-wave
  (function (name value)
    (if (or (is-number value) (is-call-to 'wave value)) value
    (if (and (is-formula value) (not (contains-item (list-variables value) 't))
             (is-empty (list-variables value)))
        value
    (if (and (is-formula value) (is-empty (remove-time (list-variables value))))
        (list 'wave 'formula value)
        (fail name "expects volts, a wave like sine(5, 50), or a formula of t, got" (format-math value)))))))

(define remove-time
  (function (names) (keep-items (function (name) (not (= name 't))) names)))

(document 'voltage_source "Circuits" "voltage_source(plus, minus, volts)" "Keeps plus at volts above minus: a battery, or a signal generator with a wave."
  '(("plus, minus" "the nodes")
   ("volts" "a number, a wave like sine(5, 50) or square(1, 1e3), or a formula of t"))
  "voltage_source(\"in\", \"gnd\", sine(5, 50))")

(define math:voltage_source
  (function (plus minus volts)
    (build-part 'voltage_source "voltage_source" plus minus (expect-wave "voltage_source" volts))))

(document 'current_source "Circuits" "current_source(plus, minus, amperes)" "Pushes amperes into plus, and takes them out of minus."
  '(("plus, minus" "the nodes")
   ("amperes" "a number, a wave, or a formula of t"))
  "current_source(\"a\", \"gnd\", 1e-3)")

(define math:current_source
  (function (plus minus amperes)
    (build-part 'current_source "current_source" plus minus (expect-wave "current_source" amperes))))

(document 'probe "Circuits" "probe(node, reference, label)" "Connects a scope channel to a node. The channels take the colors of a real scope."
  '(("node" "the node to look at")
   ("reference" "optional: the node the scope compares to. The ground by default")
   ("label" "optional: a name for the channel"))
  "probe(\"out\")")

(define math:probe
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 1) (> count 3)) (fail "probe expects a node, like probe(\"out\")"))
    (define plus (read-node-name "probe" (first arguments)))
    (define minus (if (>= count 2) (read-node-name "probe" (get-second arguments)) ground-name))
    (define label
      (if (= count 3) (get-third arguments)
      (if (= minus ground-name) plus (join-texts plus " - " minus))))
    (if (not (is-text label)) (fail "probe expects its label as a text, got" (format-math label)))
    (list 'probe plus minus label)))

; ---- Waves ----

(define expect-wave-number
  (function (name what value)
    (if (not (or (is-number value) (and (is-formula value) (is-empty (list-variables value)))))
        (fail name "expects a number for" what ", got" (format-math value)))
    value))

(define expect-frequency
  (function (name value)
    (expect-wave-number name "the frequency" value)
    (if (and (is-number value) (<= value 0)) (fail name "expects a frequency above 0, got" (format-math value)))
    value))

(document 'sine "Circuits" "sine(amplitude, frequency, phase)" "A sine wave for a source: amplitude*sin(2*pi*frequency*t + phase)."
  '(("amplitude" "the peak, in volts or amperes")
   ("frequency" "in Hz")
   ("phase" "optional, in radians"))
  "sine(5, 50)")

(define math:sine
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 2) (> count 3)) (fail "sine expects an amplitude and a frequency, like sine(5, 50)"))
    (list 'wave 'sine
      (expect-wave-number "sine" "the amplitude" (first arguments))
      (expect-frequency "sine" (get-second arguments))
      (if (= count 3) (expect-wave-number "sine" "the phase" (get-third arguments)) 0))))

(document 'square "Circuits" "square(amplitude, frequency, duty)" "A square wave from 0 to amplitude, high for the first part of each period."
  '(("amplitude" "the high level")
   ("frequency" "in Hz")
   ("duty" "optional: the high part of a period, 1/2 by default"))
  "square(5, 100)")

(define math:square
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 2) (> count 3)) (fail "square expects an amplitude and a frequency, like square(5, 100)"))
    (define duty (if (= count 3) (get-third arguments) (/ 1 2)))
    (if (not (and (is-number duty) (> duty 0) (< duty 1))) (fail "square expects a duty between 0 and 1, got" (format-math duty)))
    (list 'wave 'square
      (expect-wave-number "square" "the amplitude" (first arguments))
      (expect-frequency "square" (get-second arguments))
      duty)))

(document 'triangle "Circuits" "triangle(amplitude, frequency)" "A triangle wave from -amplitude to amplitude."
  '(("amplitude" "the peak")
   ("frequency" "in Hz"))
  "triangle(1, 1e3)")

(define math:triangle
  (function (amplitude frequency)
    (list 'wave 'triangle (expect-wave-number "triangle" "the amplitude" amplitude) (expect-frequency "triangle" frequency))))

(document 'samples "Circuits" "samples(signal, rate)" "A source that plays a list of numbers, rate per second, then starts over. Feeds modulated signals into a circuit."
  '(("signal" "a list of numbers")
   ("rate" "samples per second"))
  "samples([0, 1, 0, -1], 1e3)")

(define math:samples
  (function (signal rate)
    (expect-math-list signal)
    (if (is-empty (rest signal)) (fail "samples expects a list with numbers in it"))
    (list 'wave 'samples (expect-frequency "samples" rate) signal)))

; ---- Circuits ----

; Parts, probes, and lists of them, in one flat list.
(define collect-circuit-items
  (function (arguments)
    (fold-items
      (function (found argument)
        (if (or (is-call-to 'part argument) (is-call-to 'probe argument)) (join-lists found (list argument))
        (if (is-call-to 'schematic argument) (join-lists found (rest argument))
        (if (is-math-list argument) (join-lists found (collect-circuit-items (rest argument)))
            (fail "schematic expects parts like resistor(\"a\", \"b\", 1e3) and probes, got" (format-math argument))))))
      '()
      arguments)))

(document 'schematic "Circuits" "schematic(parts...)" "Draws a circuit. Give it to scope to see its probes, or to transfer."
  '(("parts..." "resistors, capacitors, inductors, diodes, transistors, op-amps, switches, transformers, sources and probes, or lists of them"))
  "schematic(voltage_source(\"in\", 0, 5), resistor(\"in\", \"out\", 1e3), resistor(\"out\", 0, 2e3), probe(\"out\"))")

(define math:schematic
  (function (arguments)
    (define items (collect-circuit-items arguments))
    (if (not (has-item (function (item) (is-call-to 'part item)) items))
        (fail "schematic needs parts, like resistor(\"a\", \"b\", 1e3)"))
    (define circuit (prepend 'schematic items))
    (check-circuit-netlist (read-circuit-netlist circuit))
    circuit))

(define expect-circuit
  (function (name value)
    (if (not (is-call-to 'schematic value))
        (fail name "expects a circuit made by schematic(...), got" (format-math value)))
    value))

(document 'scope "Circuits" "scope(circuit, duration) or scope(signals..., rate)" "An oscilloscope: the probes of a circuit from the moment it is switched on, and once steady. Or lists of samples."
  '(("circuit" "made by schematic(...), with probes")
   ("duration" "how many seconds the screen shows. Optional: 5 periods of the sources")
   ("signals..., rate" "lists of numbers, and how many samples per second"))
  "scope(sine(5, 50))")

(define math:scope
  (function (arguments)
    (if (is-empty arguments) (fail "scope expects a circuit, like scope(rc, 0.01), or signals and a rate"))
    (define subject (first arguments))
    (if (is-call-to 'schematic subject) (build-circuit-scope subject (rest arguments))
    (if (or (is-call-to 'wave subject) (is-call-to 'part subject))
        (build-circuit-scope (wave-test-circuit subject) (rest arguments))
        (build-signal-scope arguments '() nothing)))))

(define build-circuit-scope
  (function (circuit rest-arguments)
    (if (> (count-items rest-arguments) 1) (fail "scope expects a circuit and a duration, like scope(rc, 0.01)"))
    (define duration (if (is-empty rest-arguments) nothing (first rest-arguments)))
    (if (not (= duration nothing))
        (do (expect-wave-number "scope" "the duration" duration)
            (if (and (is-number duration) (<= duration 0)) (fail "scope expects a duration above 0, got" (format-math duration)))))
    (build-circuit-scope-picture circuit duration)))

; scope(sine(5, 50)): the wave on a source, with a probe.
(define wave-test-circuit
  (function (subject)
    (if (is-call-to 'part subject) (math:schematic (list subject))
        (math:schematic (list (math:voltage_source "out" ground-name subject) (math:probe (list "out")))))))

; scope(s1, s2, rate): the last argument is the rate. Texts before it label the channels.
(define build-signal-scope
  (function (arguments labels symbol-step)
    (if (< (count-items arguments) 2) (fail "scope expects signals and a rate, like scope(signal, 8000)"))
    (define rate (get-item-at arguments (- (count-items arguments) 1)))
    (expect-frequency "scope" rate)
    (define signals (take-items (- (count-items arguments) 1) arguments))
    (map-items (function (signal) (expect-real-signal "scope" signal)) signals)
    (if (> (count-items signals) 4) (fail "scope shows up to 4 signals"))
    (build-signal-scope-picture signals rate labels symbol-step)))

(define expect-real-signal
  (function (name signal)
    (if (not (is-math-list signal)) (fail name "expects lists of numbers, got" (format-math signal)))
    (if (is-empty (rest signal)) (fail name "expects lists with numbers in them"))
    signal))

; ---- Transfer functions, exact ----

(define circuit-parts
  (function (circuit) (keep-items (function (item) (is-call-to 'part item)) (rest circuit))))

; How many nodes a part has after its value: the base of a transistor, the output of an op-amp...
(define count-extra-nodes
  (function (kind)
    (if (contains-item '(npn pnp nmos pmos opamp) kind) 1
    (if (= kind 'transformer) 2 0))))

; Every node but the ground, in the order the parts name them.
(define list-circuit-nodes
  (function (circuit)
    (fold-items
      (function (found part)
        (fold-items
          (function (known node)
            (if (or (= node ground-name) (contains-item known node)) known (join-lists known (list node))))
          found
          (join-lists (list (get-third part) (get-item-at part 3))
                      (take-items (count-extra-nodes (get-second part)) (drop-items 5 part)))))
      '()
      (circuit-parts circuit))))

; How many currents of its own a part adds to the unknowns: voltage sources, inductors, op-amps...
(define count-own-currents
  (function (kind)
    (if (contains-item '(voltage_source inductor current_probe opamp) kind) 1
    (if (= kind 'transformer) 2 0))))

(define has-branch-current
  (function (part) (> (count-own-currents (get-second part)) 0)))

; Where a node sits among the unknowns, from 0. nothing for the ground.
(define find-node-position
  (function (nodes node)
    (define position 0)
    (define found nothing)
    (map-items
      (function (known)
        (if (= known node) (set found position))
        (set position (+ position 1)))
      nodes)
    found))

(load "semiconductors.lisp")
(load "circuit_parts.lisp")
(load "steady_state.lisp")
(load "circuit_equations.lisp")
(load "circuit_pictures.lisp")
(load "operating_point.lisp")
