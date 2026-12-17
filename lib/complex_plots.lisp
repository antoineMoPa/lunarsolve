; Plots of complex formulas, which the graphics card draws in the web page:
;
;   (plot complex (z) ((start end) (start end)) ((text latex formula)))
;   (plot fractal (z c) ranges ((text latex formula iterations)))   z starts at 0, c is the pixel
;   (plot fractal (z) ranges ((text latex formula iterations)))     z is the pixel, a Julia set
;
; plot_complex(z^2 - 1) colors each point by the angle of the value (hue) and its size.
; fractal(z^2 + c) draws the Mandelbrot set. fractal(z^2 + (-4/5 + 39/250*i)) draws a Julia set.

(load "plots.lisp")

(define default-fractal-iterations 200)

(define find-complex-names
  (function (formula)
    (sort-items are-names-in-order (list-variables formula))))

(define expect-one-formula
  (function (name arguments)
    (if (is-empty arguments) (fail "write a formula, like" (join-texts name "(z^2 - 1)")))
    (define formula (math:simplify (first arguments)))
    (if (not (is-formula formula)) (fail name "expects a formula, got" (format-math formula)))
    formula))

(define math:plot_complex
  (function (arguments)
    (define formula (expect-one-formula "plot_complex" arguments))
    (define names (find-complex-names formula))
    (if (not (= (count-items names) 1))
        (fail "plot_complex needs a formula with one unknown, like plot_complex(z^2 - 1), and this has"
              (count-items names)))
    (define bounds (rest arguments))
    (if (not (or (is-empty bounds) (= (count-items bounds) 2)))
        (fail "write the range like plot_complex(z^2 - 1, -3, 3)"))
    (define range
      (if (is-empty bounds) (list -2 2) (build-plot-range (first bounds) (get-second bounds))))
    (list 'plot 'complex names (list range range)
      (list (list (format-math formula) (format-latex formula) formula)))))

(define math:fractal
  (function (arguments)
    (define formula (expect-one-formula "fractal" arguments))
    (define names (find-complex-names formula))
    (define has-c (contains-item names 'c))
    (if (or (not (contains-item names 'z))
            (not (= (count-items names) (if has-c 2 1))))
        (fail "fractal needs a formula of z, and maybe c, like fractal(z^2 + c)"))
    (define iterations (if (= (count-items arguments) 2) (get-second arguments) default-fractal-iterations))
    (if (or (> (count-items arguments) 2) (not (is-integer iterations)) (< iterations 1) (> iterations 5000))
        (fail "the number of iterations is a whole number from 1 to 5000, like fractal(z^2 + c, 500)"))
    (list 'plot 'fractal (if has-c '(z c) '(z))
      (if has-c '((-11/5 4/5) (-6/5 6/5)) '((-3/2 3/2) (-6/5 6/5)))
      (list (list (format-math formula) (format-latex formula) formula iterations)))))
