; circuit parts: op-amps, switches, current probes, transformers, charged capacitors, and the DC
; operating point. Answers worked out by hand.
(group "gives exact operating points of linear circuits")
(math "div = schematic(voltage_source(\"in\", 0, 9), resistor(\"in\", \"out\", 2e3), resistor(\"out\", 0, 1e3))")
(math "voltages(div)" "[[in, 9], [out, 3]]")
(math "voltages(div, \"out\")" "3")
(math "voltages(div, \"gnd\")" "0")
(math-contains "voltages(div, \"zz\")" "no node")
(math "currents(div)" "[[V1, -3/1000], [R1, 3/1000], [R2, 3/1000]]")
; The capacitor is open, the inductor a wire.
(math "voltages(schematic(voltage_source(\"in\", 0, 6), inductor(\"in\", \"a\", 1), resistor(\"a\", \"out\", 1e3), resistor(\"out\", 0, 2e3), capacitor(\"out\", 0, 1e-6)), \"out\")" "4")
; A square wave is high at t = 0, and low after half a period.
(math "voltages(schematic(voltage_source(\"in\", 0, square(5, 100)), resistor(\"in\", 0, 1)), \"in\", 6e-3)" "0")

(group "solves op-amps")
(math "amp = schematic(voltage_source(\"in\", 0, 1), opamp(\"in\", \"fb\", \"out\"), resistor(\"out\", \"fb\", 9e3), resistor(\"fb\", 0, 1e3))")
(math "transfer(amp, \"out\")" "10")
(math "voltages(amp, \"out\")" "10")
(math "transfer(schematic(voltage_source(\"in\", 0, 1), resistor(\"in\", \"m\", 1e3), opamp(0, \"m\", \"out\"), resistor(\"m\", \"out\", 1e3), capacitor(\"m\", \"out\", 1e-6)), \"out\")" "-1000/(s + 1000)")
; The same amplifier with rails at ±5 V: 10 times 1 V would be 10 V, it stops near 5.
(math "voltages(schematic(voltage_source(\"in\", 0, 1), opamp(\"in\", \"fb\", \"out\", 5), resistor(\"out\", \"fb\", 9e3), resistor(\"fb\", 0, 1e3)), \"out\")" "5")
(math-contains "voltages(schematic(voltage_source(\"in\", 0, 1/10), opamp(\"in\", \"fb\", \"out\", 5), resistor(\"out\", \"fb\", 9e3), resistor(\"fb\", 0, 1e3)), \"out\")" "0.9998")
(math "simulate(schematic(voltage_source(\"in\", 0, sine(1, 50)), opamp(\"in\", 0, \"out\", 0, 5), probe(\"out\")), 20e-3, 400)" "[0, 5, 5, 5, 5/2, 0, 0, 0]")

(group "closes and opens switches")
; 9 V on 10 µF, closing at 2 ms into 1 kΩ: τ = 10 ms, so 9/e at 12 ms.
(math "rc = schematic(capacitor(\"c\", 0, 10e-6, 9), switch(\"c\", \"r\", 2e-3), resistor(\"r\", 0, 1e3), probe(\"c\"))")
(math-contains "simulate(rc, 13e-3, 1e3)[1]" "9")
(math-contains "simulate(rc, 13e-3, 1e3)[13]" "3.3")
; Closed from the start, open at 1 ms: the capacitor keeps what it had.
(math-contains "simulate(schematic(voltage_source(\"in\", 0, 5), switch(\"in\", \"c\", 0, 1e-3), resistor(\"c\", 0, 1e3), probe(\"c\")), 3e-3, 2e3)" "[0, 4.99")
(math "voltages(schematic(voltage_source(\"in\", 0, 5), switch(\"in\", \"c\", 1e-3), resistor(\"c\", 0, 1e3)), \"c\", 2e-3)" "4.99995")

(group "reads currents with a current probe")
(math-contains "simulate(schematic(voltage_source(\"in\", 0, 5), current_probe(\"in\", \"a\"), resistor(\"a\", 0, 1e3)), 2e-3, 1e3)" "0.005")
(math "currents(schematic(voltage_source(\"in\", 0, 5), current_probe(\"in\", \"a\", \"I\"), resistor(\"a\", 0, 1e3)))" "[[V1, -1/200], [A1, 1/200], [R1, 1/200]]")

(group "steps a voltage down with a transformer")
(math "transfer(schematic(voltage_source(\"in\", 0, 1), transformer(\"in\", 0, \"s\", 0, 10), resistor(\"s\", 0, 1e3)), \"s\")" "1/10")
(math "simulate(schematic(voltage_source(\"in\", 0, sine(230, 50)), transformer(\"in\", 0, \"s\", 0, 10), resistor(\"s\", 0, 100), probe(\"s\")), 20e-3, 1e3)[6]" "23")

(group "starts capacitors charged")
(math "simulate(schematic(capacitor(\"c\", 0, 1e-6, 5), resistor(\"c\", 0, 1e3), probe(\"c\")), 1e-3, 1e3)[1]" "5")
; Two in series share the volts: 3 and 2, discharged through 1 kΩ.
(math-contains "simulate(schematic(capacitor(\"a\", \"b\", 1e-6, 3), capacitor(\"b\", 0, 1e-6, 2), resistor(\"a\", 0, 1e3), probe(\"a\"), probe(\"b\")), 1e-3, 2e3)" "[[5, ")

(group "reports mistakes with the new parts")
(math-contains "opamp(\"a\", \"b\")" "3 nodes")
(math-contains "opamp(\"a\", \"b\", \"a\")" "also an input")
(math-contains "opamp(\"a\", \"b\", \"c\", 5, 0)" "below the high")
(math-contains "switch(\"a\", \"b\", 2e-3, 1e-3)" "after the time it closes")
(math-contains "transformer(\"a\", 0, \"b\", 0, 10, 1, 2)" "from 0 to 1")
(math-contains "transfer(schematic(voltage_source(\"in\", 0, 1), switch(\"in\", \"out\", 1), resistor(\"out\", 0, 1)), \"out\")" "a switch changes it")
