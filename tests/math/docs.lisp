; docs: help name, and documentation written with ## lines.
(group "help shows the parameters of a function")
(math "help derive"
  "derive(formula, unknown)\n  The derivative of formula.\n\n  formula  what to derive. A vector or a matrix goes item by item\n  unknown  the variable. Optional when formula has only one unknown\n\n  Example: unknown x; derive(x^3)")
(math "help(derive)"
  "derive(formula, unknown)\n  The derivative of formula.\n\n  formula  what to derive. A vector or a matrix goes item by item\n  unknown  the variable. Optional when formula has only one unknown\n\n  Example: unknown x; derive(x^3)")

(group "help names keywords and constants")
(math-contains "help for" "for k in first..last ... end\n")
(math-contains "help pi" "pi\n  3.14159..., exact in formulas.")

(group "help without a name keeps the overview")
(math-contains "help" "Try these, one line at a time:\n")
(math "help nope" "no help for nope. help alone lists the functions")

(group "documents math functions with double hash lines")
(math "## Doubles a number.\n## n: any number\n## example: twice(4)\ntwice(n) = 2n")
(math "help twice" "twice(n)\n  Doubles a number.\n\n  n  any number\n\n  Example: twice(4)")
(math "clear")
(math "help twice" "no help for twice. help alone lists the functions")
(math-contains "help expand" "expand(formula)")

(group "a double hash after code stays a comment")
(math "x = 1 ## not documentation\nx + 1" "2")
(math "## alone at the end" "nothing")
