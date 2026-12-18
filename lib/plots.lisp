; plot(formulas) describes a picture, which the web page draws:
;
;   (plot kind (axis names...) ((start end)...) ((text latex formula)...))
;
;   curves     one unknown                 y = sin(x)
;   contours   equations, two unknowns     x^2 + y^2 == 4
;   heights    two unknowns                z = x*y
;   surfaces   equations, three unknowns   x^2 + y^2 + z^2 == 4
;
; The formulas of contours and surfaces are zero on the line or surface. The ranges are ()
; when the program gives none.
;
; t is the time. A formula with t is animated: plot(sin(x + t)). t is not an axis. Its range
; comes last, like plot(sin(x + t), x, -5, 5, t, 0, 1), and is 0 to 2*pi when the program gives
; none. The plot ends with that range, or with () when it is still:
;
;   (plot kind (axis names...) ((start end)...) ((text latex formula)...) (start end))

(load "latex.lisp")
(load "library.lisp")

(document 'plot "Plots" "plot(formulas..., x, start, end)" "Draws curves, surfaces, contours of equations. A formula with t moves."
  '(("formulas..." "one or more formulas, or a list of them. An equation draws its contour")
   ("x" "the axis to vary. Optional")
   ("start, end" "the range of the axis. Optional: -10 to 10"))
  "unknown x; plot(sin(x), x/3)")

(define math:plot
  (function (arguments)
    (if (is-empty arguments) (fail "write what to plot, like plot(sin(x))"))
    (define formula-count (count-plotted-formulas arguments))
    (define items
      (map-items math:simplify
        (fold-items (function (found argument) (join-lists found (list-plotted-values argument)))
                    '()
                    (take-items formula-count arguments))))
    (set arguments (drop-items formula-count arguments))
    (if (is-empty items) (fail "write what to plot, like plot(sin(x))"))
    (define time-range (find-time-range (skip-bare-range arguments)))
    (set arguments
      (join-lists (take-items (- (count-items arguments) (count-items (skip-bare-range arguments))) arguments)
                  (remove-time-triples (skip-bare-range arguments))))
    (if (> (count-items items) 8) (fail "plot draws up to 8 formulas at once"))
    (map-items check-plotted-value items)
    (define all-names
      (sort-items are-names-in-order
        (fold-items
          (function (found item)
            (join-lists found
              (keep-items (function (name) (not (contains-item found name)))
                          (list-variables item))))
          '()
          items)))
    (define is-animated (contains-item all-names time-name))
    (define names (remove-time-name all-names))
    (define has-equation (has-item is-comparison items))
    (define count (count-items names))
    (if (> count 3)
        (fail (join-texts "plot draws up to 3 unknowns, and this has "
                          (join-with ", " (map-items format-value names))
                          ". Give some of them a value")))
    (if (and (= count 3) (not has-equation))
        (fail "with 3 unknowns, plot needs an equation, like x + y + z == 1"))
    (define kind
      (if (= count 3) 'surfaces
      (if has-equation 'contours
      (if (= count 2) 'heights 'curves))))
    (define axis-names
      (complete-axis-names names (if (or (= kind 'curves) (= kind 'contours)) 2 3)))
    (define input-count (if (= kind 'curves) 1 (if (= kind 'surfaces) 3 2)))
    (list 'plot kind axis-names
      (read-plot-ranges (take-items input-count axis-names) arguments)
      (map-items
        (function (item)
          (list (format-math item) (format-latex item) (build-plotted-formula kind axis-names item)))
        items)
      (choose-time-range is-animated time-range))))

(define time-name 't)

; Seconds, so that sin(x + t) loops once in 2*pi seconds.
(define default-time-range (list 0 6.283185307179586))

(define remove-time-name
  (function (names) (keep-items (function (name) (not (= name time-name))) names)))

; plot(f, -5, 5, t, 0, 1): the bare range comes first, then the named ones.
(define skip-bare-range
  (function (arguments)
    (if (and (not (is-empty arguments)) (is-number (first arguments))) (drop-items 2 arguments) arguments)))

; Looks through the named ranges, three arguments each.
(define find-time-range
  (function (arguments)
    (define found nothing)
    (while (>= (count-items arguments) 3)
      (if (= (first arguments) time-name)
          (set found (build-plot-range (get-second arguments) (get-third arguments))))
      (set arguments (drop-items 3 arguments)))
    found))

(define remove-time-triples
  (function (arguments)
    (if (< (count-items arguments) 3) arguments
    (if (= (first arguments) time-name) (remove-time-triples (drop-items 3 arguments))
        (join-lists (take-items 3 arguments) (remove-time-triples (drop-items 3 arguments)))))))

(define choose-time-range
  (function (is-animated found)
    (if (and (not is-animated) (not (= found nothing)))
        (fail "the formula has no t, so there is nothing to animate"))
    (if (not is-animated) '()
    (if (= found nothing) default-time-range found))))

; plot(gelu(x), relu(x), -4, 4): the formulas come first, until a number starts the ranges,
; or an unknown followed by a number, as in plot(x*y, x, -5, 5, y, 0, 1).
(define count-plotted-formulas
  (function (arguments)
    (define count 0)
    (while (and (not (is-empty arguments))
                (not (is-number (first arguments)))
                (not (and (is-unknown (first arguments))
                          (not (is-empty (rest arguments)))
                          (is-number (get-second arguments)))))
      (set count (+ count 1))
      (set arguments (rest arguments)))
    (if (= count 0) 1 count)))

(define drop-items
  (function (count items)
    (if (or (= count 0) (is-empty items)) items (drop-items (- count 1) (rest items)))))

(define list-plotted-values
  (function (value) (if (is-call-to '[] value) (rest value) (list value))))

(define check-plotted-value
  (function (value)
    (if (= value true) (fail "this equation is always true"))
    (if (= value false) (fail "this equation is never true"))
    (if (and (is-comparison value) (not (is-call-to '== value)))
        (fail "plot cannot draw" (format-math value) "yet, only equations with =="))
    (if (not (or (is-comparison value) (is-formula value)))
        (fail "cannot plot" (format-math value)))))

(define are-names-in-order
  (function (left right) (< (format-value left) (format-value right))))

(define take-items
  (function (count items)
    (if (or (= count 0) (is-empty items)) '()
        (prepend (first items) (take-items (- count 1) (rest items))))))

; (x) -> (x y), and (y) -> (y x)
(define complete-axis-names
  (function (names count)
    (define unused
      (keep-items (function (name) (not (contains-item names name))) '(x y z)))
    (take-items count (join-lists names unused))))

; Equations become left - right. Next to equations, a plain formula means y = formula.
(define build-plotted-formula
  (function (kind axis-names item)
    (if (is-comparison item) (subtract (get-second item) (get-third item))
    (if (= kind 'contours)
        (if (contains-variable item (get-second axis-names))
            (fail "write" (format-math item) "as an equation to plot it with the others")
            (subtract (get-second axis-names) item))
    (if (= kind 'surfaces)
        (fail "write" (format-math item) "as an equation to plot it with the others")
        item)))))

; plot(f, -5, 5) uses one range for every axis. plot(f, x, -5, 5, y, 0, 1) names them.
(define read-plot-ranges
  (function (names arguments)
    (if (is-empty arguments) '()
    (if (= (count-items arguments) 2)
        (do (define range (build-plot-range (first arguments) (get-second arguments)))
            (map-items (function (name) range) names))
        (map-items (function (name) (find-plot-range name names arguments)) names)))))

(define plot-usage "write the ranges like plot(x^2, -5, 5) or plot(x*y, x, -5, 5, y, 0, 1)")

(define find-plot-range
  (function (name names arguments)
    (define found nothing)
    (while (not (is-empty arguments))
      (if (or (< (count-items arguments) 3) (not (contains-item names (first arguments))))
          (fail plot-usage))
      (if (= (first arguments) name)
          (set found (build-plot-range (get-second arguments) (get-third arguments))))
      (set arguments (rest (rest (rest arguments)))))
    (if (= found nothing)
        (fail (join-texts "plot also needs a range for " (format-value name))))
    found))

(define build-plot-range
  (function (start end)
    (if (not (are-numbers start end)) (fail plot-usage))
    (if (not (< start end)) (fail "a range goes from a smaller to a larger number"))
    (list start end)))
