; heatmap(formula) colors each point by the value of a formula. The web page draws:
;
;   (plot heatmap (x y) ranges ((text latex formula)) time)              a flat map
;   (plot volume (x y z) ranges ((text latex formula)) time)             a cloud, a surface or cuts
;   (plot surfaces (x y z) ranges ((text latex surface formula)) time)   colors on a surface
;   (plot spherical (theta phi) () ((text latex radius formula)) time)   a radius for each direction
;
; The ranges and the time are those of plots.lisp.

(load "plots.lisp")

(define expect-colored-formula
  (function (name arguments example)
    (if (is-empty arguments) (fail (join-texts "write a formula, like " example)))
    (define formula (math:simplify (first arguments)))
    (if (not (is-formula formula)) (fail name "expects a formula, got" (format-math formula)))
    formula))

; The bare range and the named ones, without the one of t.
(define remove-time-range
  (function (arguments)
    (define named (skip-bare-range arguments))
    (join-lists (take-items (- (count-items arguments) (count-items named)) arguments)
                (remove-time-triples named))))

(document 'heatmap "Plots" "heatmap(formula, surface, x, start, end)" "Colors each point by the value of formula. With 3 unknowns, as a cloud, a surface or cuts in a box."
  '(("formula" "a formula with up to 3 unknowns. With t, it moves")
   ("surface" "an equation, like z == x*y: colors that surface instead. Optional")
   ("x" "the axis to vary. Optional")
   ("start, end" "the range of the axis. Optional: -5 to 5"))
  "unknown x, y; heatmap(x*exp(-x^2 - y^2), -2, 2)")

(define math:heatmap
  (function (arguments)
    (define formula (expect-colored-formula "heatmap" arguments "heatmap(x*y)"))
    (set arguments (rest arguments))
    (define surface (if (is-empty arguments) nothing (math:simplify (first arguments))))
    (define has-surface (or (is-comparison surface) (= surface true) (= surface false)))
    (if has-surface (do (check-plotted-value surface) (set arguments (rest arguments))))
    (define all-names (list-variables (if has-surface (list '+ formula (get-second surface) (get-third surface)) formula)))
    (define names (sort-items are-names-in-order (remove-time-name all-names)))
    (if (> (count-items names) 3)
        (fail (join-texts "heatmap draws up to 3 unknowns, and this has "
                          (join-with ", " (map-items format-value names))
                          ". Give some of them a value")))
    (define kind (if has-surface 'surfaces (if (= (count-items names) 3) 'volume 'heatmap)))
    (define axis-names (complete-axis-names names (if (= kind 'heatmap) 2 3)))
    (list 'plot kind axis-names
      (read-plot-ranges axis-names (remove-time-range arguments))
      (list
        (if has-surface
            (list (join-texts (format-math formula) " on " (format-math surface))
                  (join-texts (format-latex formula) "\\;\\text{ on }\\;" (format-latex surface))
                  (subtract (get-second surface) (get-third surface))
                  formula)
            (list (format-math formula) (format-latex formula) formula)))
      (choose-time-range (contains-item all-names time-name) (find-time-range (skip-bare-range arguments))))))

(document 'plot_spherical "Plots" "plot_spherical(formula, radius)" "Draws a formula of theta and phi around the origin. The color is its value, the distance its size."
  '(("formula" "a formula of theta, the angle from the z axis, and phi, the angle around it")
   ("radius" "the distance from the origin. Optional: abs(formula). 1 colors a ball"))
  "unknown theta, phi; plot_spherical(real_harmonic(3, 2, theta, phi))")

(define math:plot_spherical
  (function (arguments)
    (define formula (expect-colored-formula "plot_spherical" arguments "plot_spherical(cos(theta))"))
    (set arguments (rest arguments))
    (define has-radius (not (or (is-empty arguments) (= (first arguments) time-name))))
    (define radius (if has-radius (math:simplify (first arguments)) (math:abs formula)))
    (if (not (is-formula radius)) (fail "the radius is a formula, got" (format-math radius)))
    (if has-radius (set arguments (rest arguments)))
    (if (not (is-empty (remove-time-triples arguments)))
        (fail "write plot_spherical(formula) or plot_spherical(formula, radius)"))
    (define all-names (list-variables (list '+ formula radius)))
    (define others (keep-items (function (name) (not (contains-item '(theta phi t) name))) all-names))
    (if (not (is-empty others))
        (fail "plot_spherical needs a formula of theta and phi, and this has" (join-with ", " (map-items format-value others))))
    (list 'plot 'spherical '(theta phi) '()
      (list (list (format-math formula) (format-latex formula) radius formula))
      (choose-time-range (contains-item all-names time-name) (find-time-range arguments)))))
