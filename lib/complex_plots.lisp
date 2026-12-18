; Plots of complex formulas, which the graphics card draws in the web page:
;
;   (plot complex (z) ((start end) (start end)) ((text latex formula)))
;   (plot fractal (z c) ranges ((text latex formula iterations)))   z starts at 0, c is the pixel
;   (plot fractal (z) ranges ((text latex formula iterations)))     z is the pixel, a Julia set
;
; plot_complex(z^2 - 1) colors each point by the angle of the value (hue) and its size.
; t is the time, as in plots.lisp: fractal(z^2 + exp(i*t)) is a Julia set that moves. The time
; range goes last: plot_complex(z^2 + t, -3, 3, t, 0, 1), fractal(z^2 + exp(i*t), 300, t, 0, 1).
; The plot gets it as an extra element, () when still.
; fractal(z^2 + c) draws the Mandelbrot set. fractal(z^2 + (-4/5 + 39/250*i)) draws a Julia set.

(load "plots.lisp")

(define default-fractal-iterations 200)

(define find-complex-names
  (function (formula)
    (remove-time-name (sort-items are-names-in-order (list-variables formula)))))

(define has-time
  (function (formula) (contains-item (list-variables formula) time-name)))

(define expect-one-formula
  (function (name arguments)
    (if (is-empty arguments) (fail "write a formula, like" (join-texts name "(z^2 - 1)")))
    (define formula (math:simplify (first arguments)))
    (if (not (is-formula formula)) (fail name "expects a formula, got" (format-math formula)))
    formula))

(document 'plot_complex "Plots" "plot_complex(formula)" "Colors each point z of the plane by the value of formula: the hue is the angle."
  '(("formula" "a formula of the unknown z"))
  "unknown z; plot_complex((z^2 - 1)/(z^2 + z + 1))")

(define math:plot_complex
  (function (arguments)
    (define formula (expect-one-formula "plot_complex" arguments))
    (define names (find-complex-names formula))
    (if (not (= (count-items names) 1))
        (fail "plot_complex needs a formula with one unknown, like plot_complex(z^2 - 1), and this has"
              (count-items names)))
    (define all-bounds (rest arguments))
    (define time-range (find-time-range (skip-bare-range all-bounds)))
    (define bounds
      (take-items (- (count-items all-bounds) (count-items (skip-bare-range all-bounds))) all-bounds))
    (if (not (and (or (is-empty bounds) (= (count-items bounds) 2))
                  (= (count-items (remove-time-triples (skip-bare-range all-bounds))) 0)))
        (fail "write the range like plot_complex(z^2 - 1, -3, 3)"))
    (define range
      (if (is-empty bounds) (list -2 2) (build-plot-range (first bounds) (get-second bounds))))
    (list 'plot 'complex names (list range range)
      (list (list (format-math formula) (format-latex formula) formula))
      (choose-time-range (has-time formula) time-range))))

(document 'fractal "Plots" "fractal(formula, iterations)" "Iterates z = formula from 0. With c, the Mandelbrot set. Without, a Julia set."
  '(("formula" "a formula of z, and c for each point")
   ("iterations" "how many steps per point. Optional: 100"))
  "unknown z, c; fractal(z^2 + c)")

(define math:fractal
  (function (arguments)
    (define formula (expect-one-formula "fractal" arguments))
    (define names (find-complex-names formula))
    (define has-c (contains-item names 'c))
    (if (or (not (contains-item names 'z))
            (not (= (count-items names) (if has-c 2 1))))
        (fail "fractal needs a formula of z, and maybe c, like fractal(z^2 + c)"))
    (define has-iterations (and (>= (count-items arguments) 2) (is-number (get-second arguments))))
    (define iterations (if has-iterations (get-second arguments) default-fractal-iterations))
    (define time-arguments (drop-items (if has-iterations 2 1) arguments))
    (define time-range (find-time-range time-arguments))
    (if (or (not (= (count-items (remove-time-triples time-arguments)) 0))
            (not (is-integer iterations)) (< iterations 1) (> iterations 5000))
        (fail "the number of iterations is a whole number from 1 to 5000, like fractal(z^2 + c, 500)"))
    (list 'plot 'fractal (if has-c '(z c) '(z))
      (if has-c '((-11/5 4/5) (-6/5 6/5)) '((-3/2 3/2) (-6/5 6/5)))
      (list (list (format-math formula) (format-latex formula) formula iterations))
      (choose-time-range (has-time formula) time-range))))
