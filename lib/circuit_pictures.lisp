; What the page shows for circuits and signals: schematics, scopes and constellations, as
; (picture data). The data is the JSON of webui/src/engine/engine_client.ts (SchematicDescription,
; ScopeDescription); "text" describes it in the terminal.

(define engineering-prefixes
  (list (list 1000000000 "G") (list 1000000 "M") (list 1000 "k") (list 1 "")
        (list (/ 1 1000) "m") (list (/ 1 1000000) "µ") (list (/ 1 1000000000) "n")
        (list (/ 1 1000000000000) "p") (list (/ 1 1000000000000000) "f")))

(define part-units
  '((resistor "Ω") (capacitor "F") (inductor "H") (voltage_source "V") (current_source "A")
    (diode "V") (led "V") (zener "V") (npn "") (pnp "") (nmos "V") (pmos "V")
    (opamp "V") (switch "s") (current_probe "A") (transformer "H")))

(define raise-ten-to
  (function (exponent)
    (define result 1)
    (while (> exponent 0) (set result (* 10 result)) (set exponent (- exponent 1)))
    result))

; 1.25, 3 -> "1.250". With trim, "1.25"; 2.0 -> "2".
(define format-decimal-places
  (function (number places trim)
    (define scale (raise-ten-to places))
    (define scaled (round-to-integer (* (take-absolute-value number) scale)))
    (define whole (floor (/ scaled scale)))
    (define digits (format-value (+ scale (- scaled (* whole scale)))))
    (define decimals (slice-text digits 1 (count-items digits)))
    (if trim
        (while (and (> (count-items decimals) 0)
                    (= (slice-text decimals (- (count-items decimals) 1) (count-items decimals)) "0"))
          (set decimals (slice-text decimals 0 (- (count-items decimals) 1)))))
    (join-texts (if (and (< number 0) (> scaled 0)) "-" "") (format-value whole)
                (if (= decimals "") "" (join-texts "." decimals)))))

; 1500, "Ω" -> "1.5 kΩ". 2.2e-6, "F" -> "2.2 µF".
(define format-engineering
  (function (value unit)
    (if (= value 0) (join-texts "0 " unit)
        (do
          (define size (take-absolute-value value))
          (define found
            (keep-items (function (prefix) (>= size (* (first prefix) (/ 999999 1000000)))) engineering-prefixes))
          (define prefix (if (is-empty found) (list (/ 1 1000000000000000) "f") (first found)))
          (define symbol (join-texts (get-second prefix) unit))
          (define text (format-decimal-places (/ value (first prefix)) 3 true))
          (if (= symbol "") text (join-texts text " " symbol))))))

; "sine 5 V 50 Hz", for the schematic.
(define describe-wave
  (function (wave unit)
    (if (not (is-call-to 'wave wave))
        (if (or (is-number wave) (is-empty (list-variables wave)))
            (format-engineering (evaluate-to-number wave) unit)
            (join-texts (format-math wave) " " unit))
        (do
          (define kind (get-second wave))
          (define describe-number (function (value unit) (format-engineering (evaluate-to-number value) unit)))
          (if (= kind 'samples)
              (join-texts (format-value (count-items (rest (get-item-at wave 3)))) " samples at "
                          (describe-number (get-third wave) "Hz"))
          (if (= kind 'formula) (join-texts (format-math (get-third wave)) " " unit)
              (join-texts (format-value kind) " " (describe-number (get-third wave) unit) " "
                          (describe-number (get-item-at wave 3) "Hz"))))))))

(define describe-part-value
  (function (part)
    (define kind (first part))
    (define unit (find-table-entry part-units kind))
    (define amount (get-item-at part 4))
    (if (= kind 'capacitor)
        (join-texts (format-engineering amount unit)
                    (if (> (count-items part) 5) (join-texts ", " (format-engineering (get-item-at part 5) "V")) ""))
    (if (= kind 'opamp)
        (if (= amount nothing) "ideal"
            (join-texts (format-engineering (first amount) "V") " to " (format-engineering (get-second amount) "V")))
    (if (= kind 'switch) (describe-switch amount)
    (if (= kind 'current_probe) "ammeter"
    (if (= kind 'transformer)
        (join-texts (format-decimal-places (first amount) 3 true) ":1"
                    (if (= (get-third amount) 1) "" (join-texts ", k " (format-decimal-places (get-third amount) 3 true))))
        (describe-common-part-value part))))))))

; "closes at 1 ms", "closed 1 ms to 2 ms", "square 1 V 50 kHz".
(define describe-switch
  (function (schedule)
    (if (not (is-timed-schedule schedule)) (describe-wave schedule "V")
        (do
          (define closes (get-second schedule))
          (define opens (get-third schedule))
          (if (= opens nothing) (join-texts "closes at " (format-engineering closes "s"))
          (if (= closes 0) (join-texts "opens at " (format-engineering opens "s"))
              (join-texts "closed " (format-engineering closes "s") " to " (format-engineering opens "s"))))))))

(define describe-common-part-value
  (function (part)
    (define unit (find-table-entry part-units (first part)))
    (if (is-source-kind (first part))
        (describe-wave (get-item-at part 4) unit)
    (if (or (= (first part) 'npn) (= (first part) 'pnp))
        (join-texts "gain " (format-engineering (get-item-at part 4) unit))
    (if (or (= (first part) 'nmos) (= (first part) 'pmos))
        (join-texts "Vt " (format-engineering (first (get-item-at part 4)) unit))
        (format-engineering (get-item-at part 4) unit))))))

(define find-node-name
  (function (netlist node) (get-item-at (netlist-nodes netlist) node)))

; probes: the scope channels, colored by their position.
(define describe-schematic-data
  (function (netlist probes)
    (define channel -1)
    (list 'json-object "kind" "schematic"
      "parts"
      (map-items
        (function (part)
          (list 'json-object "kind" (first part) "label" (get-second part) "value" (describe-part-value part)
                "nodes" (map-items (function (node) (find-node-name netlist node)) (list-part-nodes part))))
        (netlist-parts netlist))
      "probes"
      (map-items
        (function (probe)
          (set channel (+ channel 1))
          (list 'json-object "channel" channel "label" (first probe) "unit" (find-probe-unit probe)
                "part" (if (is-current-probe probe) (get-second (get-item-at (netlist-parts netlist) (get-item-at probe 3))) nothing)
                "plus" (find-node-name netlist (get-second probe)) "minus" (find-node-name netlist (get-third probe))))
        probes))))

; "circuit: V1 5 V in-gnd, R1 1 kΩ in-out"
(define describe-schematic-text
  (function (netlist)
    (join-texts "circuit: "
      (join-with ", "
        (map-items
          (function (part)
            (join-texts (get-second part) " " (describe-part-value part) " "
                        (join-with "-" (map-items (function (node) (find-node-name netlist node)) (list-part-nodes part)))))
          (netlist-parts netlist))))))

(define build-schematic-picture
  (function (circuit)
    (define netlist (read-circuit-netlist circuit))
    (define data (describe-schematic-data netlist (take-items 4 (netlist-probes netlist))))
    (list 'picture (join-lists data (list "text" (describe-schematic-text netlist))))))

; ---- Scopes ----

; Channels: (label unit) each. runs: floats per channel. steady: floats per channel, or nothing.
(define describe-scope-text
  (function (channels display transient steady)
    (define describe-range
      (function (values)
        (join-texts (format-decimal-places (floats-min values) 4 false) " to "
                    (format-decimal-places (floats-max values) 4 false))))
    (define lines (list (join-texts "scope (" display "), in lunarsolve --web:")))
    (define index 0)
    (map-items
      (function (channel)
        (define unit (get-second channel))
        (define line (join-texts "  " (first channel) ": " (describe-range (get-item-at transient index)) " " unit))
        (if (not (= steady nothing))
            (set line (join-texts line ", steady " (describe-range (get-item-at steady index)) " " unit)))
        (set lines (join-lists lines (list line)))
        (set index (+ index 1)))
      channels)
    (join-with "\n" lines)))

(define describe-scope-run
  (function (step values)
    (list 'json-object "start" 0 "step" step "values" (map-items (function (trace) (floats-round trace 7)) values))))

; A scope picture. options: (schematic steady-note display period symbol-step), nothing for none.
(define build-scope-picture
  (function (channels step transient steady options)
    (define display (get-third options))
    (list 'picture
      (list 'json-object "kind" "scope"
        "text" (describe-scope-text channels display transient steady)
        "schematic" (first options)
        "channels" (map-items (function (channel) (list 'json-object "label" (first channel) "unit" (get-second channel))) channels)
        "transient" (describe-scope-run step transient)
        "steady" (if (= steady nothing) nothing (describe-scope-run step steady))
        "steadyNote" (get-second options)
        "display" display
        "period" (get-item-at options 3)
        "symbolStep" (get-item-at options 4)))))

(define plays-samples
  (function (netlist)
    (has-item (function (part) (define wave (get-item-at part 4)) (and (is-call-to 'wave wave) (= (get-second wave) 'samples)))
              (netlist-sources netlist))))

; The screen time: one period of samples, 5 periods of other sources, or until the circuit settles.
(define choose-scope-duration
  (function (netlist period)
    (if (= period nothing) (estimate-settling-time netlist)
    (if (plays-samples netlist) period (* 5 period)))))

; scope(circuit, duration): the probes from switch-on, and in the steady state at the same times.
(define build-circuit-scope-picture
  (function (circuit duration)
    (define netlist (read-circuit-netlist circuit))
    (define probes (list-scope-probes netlist))
    (if (is-empty probes) (fail "scope needs a probe, like probe(\"out\")"))
    (define common (find-common-period netlist))
    (define period (if (= (first common) 'period) (get-second common) nothing))
    (set duration (if (= duration nothing) (choose-scope-duration netlist period) (evaluate-to-number duration)))
    (if (not (> duration 0)) (fail "scope needs a duration above 0"))
    (define step (/ duration (- screen-points 1)))
    (define transient (run-circuit-from-switch-on netlist probes step screen-points (choose-substeps netlist step)))
    ; Only constant sources: any period shows the same flat lines.
    (define steady
      (if (= (first common) 'note) nothing
          (run-circuit-steady-state netlist probes (if (= period nothing) duration period) step screen-points)))
    (build-scope-picture
      (map-items (function (probe) (list (first probe) (find-probe-unit probe))) probes)
      step transient steady
      (list (describe-schematic-data netlist probes)
            (if (= (first common) 'note) (get-second common)
            (if (= steady nothing) "this circuit has no steady state: it oscillates, or it never repeats" nothing))
            "yt" period nothing))))

; scope(signals..., rate): the samples as they are. labels name the channels, CH1... otherwise.
(define build-signal-scope-picture
  (function (signals rate labels symbol-step)
    (define index 0)
    (define channels
      (map-items
        (function (signal)
          (set index (+ index 1))
          (list (if (<= index (count-items labels)) (get-item-at labels (- index 1)) (join-texts "CH" (format-value index))) ""))
        signals))
    (build-scope-picture channels (/ 1 (evaluate-to-number rate)) (map-items convert-values-to-floats signals) nothing
      (list nothing "these are samples: the scope shows them as they are" "yt" nothing symbol-step))))

; ---- Data that draws itself ----

; scope(sine(5, 50)) and a wave shown alone: the wave on a source, with a probe on it.
(define build-wave-test-circuit
  (function (wave)
    (list 'schematic (list 'part 'voltage_source "out" ground-name wave) (list 'probe "out" ground-name "out"))))

(register-picture-maker 'schematic build-schematic-picture)
(register-picture-maker 'part (function (part) (build-schematic-picture (list 'schematic part))))
(register-picture-maker 'wave (function (wave) (build-circuit-scope-picture (build-wave-test-circuit wave) nothing)))
(register-picture-maker 'probe
  (function (probe)
    (define text (join-texts "a scope probe on " (get-second probe)))
    (list 'picture (list 'json-object "kind" "text" "text" text))))
