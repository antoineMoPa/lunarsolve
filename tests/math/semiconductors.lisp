; semiconductors: operating points worked out by hand, and mistakes.
(group "drops the named voltage at 10 mA")
(math "simulate(schematic(voltage_source(\"in\", 0, 5), resistor(\"in\", \"out\", 430), diode(\"out\", 0), probe(\"out\")), 2e-3, 1e3)[2]" "7/10")
(math "simulate(schematic(voltage_source(\"in\", 0, 5), resistor(\"in\", \"out\", 300), led(\"out\", 0), probe(\"out\")), 2e-3, 1e3)[2]" "2")
(math "simulate(schematic(voltage_source(\"in\", 0, 9.1), resistor(\"in\", \"out\", 400), zener(0, \"out\", 5.1), probe(\"out\")), 2e-3, 1e3)[2]" "51/10")

(group "blocks a diode backwards")
(math "simulate(schematic(voltage_source(\"in\", 0, 5), diode(\"out\", \"in\"), resistor(\"out\", 0, 1e3), probe(\"out\")), 2e-3, 1e3)[2]" "0")

(group "multiplies the base current by the gain")
; The base gets (5 - 0.6408)/430 kΩ = 10.14 µA, so the collector 1.014 mA.
(math "simulate(schematic(voltage_source(\"vcc\", 0, 10), voltage_source(\"in\", 0, 5), resistor(\"in\", \"b\", 430e3), resistor(\"vcc\", \"c\", 1e3), npn(\"c\", \"b\", 0), probe(\"c\")), 2e-3, 1e3)[2]" "8.986239")
; The mirror image, with a pnp: 10 V less the same voltage.
(math-contains "simulate(schematic(voltage_source(\"vcc\", 0, 10), resistor(\"b\", \"low\", 430e3), voltage_source(\"low\", 0, 5), resistor(\"c\", 0, 1e3), pnp(\"c\", \"b\", \"vcc\"), probe(\"c\")), 2e-3, 1e3)[2]" "1.01376")

(group "follows the square law of a mosfet")
; K/2*(3 - 2)^2 = 50 mA in 100 Ω.
(math "simulate(schematic(voltage_source(\"vdd\", 0, 10), voltage_source(\"g\", 0, 3), resistor(\"vdd\", \"d\", 100), nmos(\"d\", \"g\", 0), probe(\"d\")), 2e-3, 1e3)[2]" "5")
(math "simulate(schematic(voltage_source(\"vdd\", 0, 10), voltage_source(\"g\", 0, 7), resistor(\"d\", 0, 100), pmos(\"d\", \"g\", \"vdd\"), probe(\"d\")), 2e-3, 1e3)[2]" "5")

(group "inverts with a cmos pair")
(math "simulate(schematic(voltage_source(\"vdd\", 0, 5), voltage_source(\"in\", 0, square(5, 100)), pmos(\"out\", \"in\", \"vdd\"), nmos(\"out\", \"in\", 0), probe(\"out\")), 20e-3, 400)" "[0, 0, 5, 5, 0, 0, 5, 5]")

(group "reports mistakes with diodes and transistors")
(math-contains "diode(\"a\")" "expects 2 nodes")
(math-contains "npn(\"c\", \"b\")" "expects 3 nodes")
(math-contains "nmos(\"d\", \"g\", \"s\", -1)" "above 0")
(math-contains "transfer(schematic(voltage_source(\"in\", 0, 5), diode(\"in\", \"out\"), resistor(\"out\", 0, 1)), \"out\")" "linear circuits")
