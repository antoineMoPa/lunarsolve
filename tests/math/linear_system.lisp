; linear_system: dense solves of the generic linear system kernel.
(group "solves dense systems")
(lisp-here "(floats-to-list (solve-linear-system '((2 1) (1 3)) '(3 5)))" "([] 4/5 7/5)")
; (1 + i)·z = 2: z = 1 - i.
(lisp-here "(solve-linear-system '((1)) '(2) '((1)) '(0))" "((floats 1) (floats -1))")
(lisp-here "(solve-linear-system '((1 1) (1 1)) '(1 2))" "run error: the linear system has no single solution")
