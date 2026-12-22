; The math language. (run-math "unknown x; derive(1/x)") -> "-1/x^2"

(load "translator.lisp")
(load "library.lisp")
(load "list_tools.lisp")
(load "discrete.lisp")
(load "plots.lisp")
(load "activations.lisp")
(load "signal.lisp")
(load "automata.lisp")
(load "complex.lisp")
(load "complex_plots.lisp")
(load "heatmaps.lisp")
(load "solve.lisp")
(load "numeric.lisp")
(load "eigen.lisp")
(load "geometry.lisp")
(load "geometry_pictures.lisp")
(load "vectors.lisp")
(load "point_sets.lisp")
(load "elimination.lisp")
(load "geometry_proofs.lisp")
(load "quantum.lisp")
(load "circuits.lisp")
(load "transfer.lisp")
(load "modulation.lisp")
(load "filter_design.lisp")
(load "bode.lisp")
(load "functions.lisp")
(load "limits.lisp")
(load "harmonics.lisp")
(load "sums.lisp")
(load "definite_integrals.lisp")
(load "vector_calculus.lisp")
(load "robotics.lisp")
(load "logic.lisp")
(load "logic_simplify.lisp")
(load "sets.lisp")
(load "inequalities.lisp")
(load "real_quantifiers.lisp")
(load "optimization.lisp")
(load "options.lisp")
(load "bar_plots.lisp")
(load "grid_search.lisp")
(load "sliders.lisp")
(load "graphs.lisp")
(load "graph_pictures.lisp")
(load "topology.lisp")
(load "persistence.lisp")
(load "knots.lisp")
(load "combinatorics.lisp")
(load "statistics.lisp")
(load "distributions.lisp")
(load "gamma_shares.lisp")
(load "amount_distributions.lisp")
(load "data_values.lisp")
(load "fitting.lisp")
(load "minimum_search.lisp")
(load "regression.lisp")
(load "projections.lisp")
(load "random_totals.lisp")
(load "polynomials.lisp")
(load "groups.lisp")
(load-text calculus-source "calculus.math")
(load-text simplify-source "simplify.math")
(load-text integrals-source "integrals.math")
(load-text series-source "series.math")
(load-text transforms-source "transforms.math")

(define run-tree
  (function (tree) ((compile-code (translate-program tree)))))

(define run-program
  (function (text) (run-tree (parse-math text))))

; ans is the last shown value. Pictures and sounds do not count.
(define remember-answer
  (function (value)
    (if (not (or (= value nothing) (is-media value)))
        ((compile-code (list 'define 'math:ans (list 'quote value)))))))

; Runs a file like a notebook: each top level statement shows its value, as in the prompt.
(define run-file
  (function (text)
    (set collects-outputs false)
    (run-statements text)))

; Runs a cell of the web page. cell-outputs then holds what it shows.
(define run-cell
  (function (text)
    (set collects-outputs true)
    (set cell-outputs '())
    (run-statements text)))

(define run-statements
  (function (text)
    (define statements (rest (parse-math text)))
    (while (not (is-empty statements))
      (define value (explain-quantifier (first statements) (run-tree (first statements))))
      (if (not (= value nothing)) (do (show-output value) (remember-answer value)))
      (set statements (rest statements)))))

; Returns the text of the last value, or nothing.
(define run-math
  (function (text)
    (define tree (parse-math text))
    (define result (run-tree tree))
    (remember-answer result)
    (define value (explain-quantifier (get-last-item tree) result))
    (if (= value nothing) nothing
    (if (is-media value) (describe-media-text value) (show-value value)))))

; The library defines its own names here, and programs cannot replace them later.
(set is-loading-library true)
(run-program calculus-source)
(run-program simplify-source)
(run-program integrals-source)
(run-program series-source)
(run-program transforms-source)
(set is-loading-library false)
(set requires-complete-docs false)

(document 'ans "Language" "ans" "The last result, of this cell or of a cell above."
  '()
  "2 + 3")

(document 'clear "Language" "clear" "Forgets every variable, function, unknown and rule."
  '()
  "")

; clear forgets what programs defined: variables, functions, unknowns and rules. Names of the
; library that a program changed, like i or e, get their first value back.
(define math:clear
  (function ()
    (restore-globals "math:" '(rule-table symbol-docs shape-conditions replaced-names))
    "Cleared: variables, functions, unknowns and rules are forgotten"))
(set protected-names (prepend 'clear protected-names))
(remember-globals)
