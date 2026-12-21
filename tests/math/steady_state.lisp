; steady_state: the shooting method of lib/steady_state.lisp, on systems that are no circuits.
(group "tells growing maps from shrinking ones")
(lisp-here "(is-unstable-map (list (floats 3/2 0) (floats 0 1/10)))" "true")
(lisp-here "(is-unstable-map (list (floats 9/10 5) (floats 0 9/10)))" "false")
(lisp-here "(is-unstable-map (list (floats 0 0) (floats 0 0)))" "false")

(group "finds where a system with a square flow settles")
; x' + x^2 = 4: x settles at 2.
(lisp "(define square-flow '((0 -1 0 -1 (^ v 2) (* 2 v) nothing nothing)))")
(lisp "(define push (list (floats-map 4 't (floats-range 0 1 1024))))")
(lisp-here "(floats-get (floats-round (first (solve-periodic-nonlinear-system '((0)) '((1)) '((1)) push 1 '((1)) square-flow '())) 6) 0)" "2")

(group "finds no steady state where a system leaves its balance")
; x' = x: 0 is a balance, but every small change grows.
(lisp-here "(solve-periodic-nonlinear-system '((-1)) '((1)) '((1)) (list (floats-map 0 't (floats-range 0 1 1024))) 1 '((1)) '() '())" "nothing")
