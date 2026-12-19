; knots: the Alexander polynomial of named knots and braids.
(group "named knots")
(math "unknown t")
(math "alexander(\"unknot\", t)" "1")
(math "alexander(\"trefoil\", t)" "t^2 - t + 1")
(math "alexander(\"figure eight\", t)" "t^2 - 3*t + 1")
(math "alexander(\"cinquefoil\", t)" "t^4 - t^3 + t^2 - t + 1")
(math "alexander(\"three twist\", t)" "2*t^2 - 3*t + 2")
(math "alexander(\"stevedore\", t)" "2*t^2 - 5*t + 2")

(group "braids")
(math "unknown t")
(math "alexander([1, 1, 1], t)" "t^2 - t + 1")
(math "alexander([-1, -1, -1], t)" "t^2 - t + 1")
(math "alexander([1], t)" "1")
(math "alexander([1, -2, 3], t)" "1")
(math "alexander([-1, 2, -1, 2, 2, 2], t)" "t^4 - 3*t^3 + 3*t^2 - 3*t + 1")
(math "alexander([-1, -1, 2, -1, 2, 2], t)" "t^4 - 3*t^3 + 5*t^2 - 3*t + 1")
(math "alexander([1, 2, 1, 2, 1, 2, 1, 2], t)" "t^6 - t^5 + t^3 - t + 1")
; An extra strand with one crossing, and a move of one crossing to the other end, change nothing.
(math "alexander([1, 1, 1, 2], t)" "t^2 - t + 1")
(math "alexander([-2, 1, -2, 1], t)" "t^2 - 3*t + 1")
; Two knots tied one after the other multiply their polynomials.
(math "alexander([1, 1, 1, 2, 2, 2], t) == expand((t^2 - t + 1)^2)" "true")
; Links: two rings linked once, and two separate rings.
(math "alexander([1, 1], t)" "t - 1")
(math "alexander([1, -1], t)" "0")

(group "at a number")
(math "alexander(\"figure eight\", -1)" "5")
(math "alexander(\"stevedore\", 1)" "-1")

(group "explains bad arguments")
(math "unknown t")
(math-contains "alexander(\"granny\", t)" "knows unknot, trefoil")
(math-contains "alexander([1, 0], t)" "not 0")
(math-contains "alexander([1/2], t)" "whole numbers")
(math-contains "alexander([20], t)" "from -12 to 12")
