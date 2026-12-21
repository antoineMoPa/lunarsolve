; draw(shapes...): describes a geometry picture as plain data, which the page draws:
;
;   (picture (json-object "kind" "geometry" "text" "..." "items" (item...)))
;
; webui/src/geometry/geometry_view.ts reads it. An item says its "shape", the "group" (which
; argument of draw it came from), a "label", a "text" and "latex" for the legend, and its
; coordinates as decimals. A shape alone in a cell is drawn too.

(load "geometry.lisp")
(load "latex.lisp")

(define maximum-drawn-items 5000)

(define is-drawn-point (function (value) (or (is-point value) (is-space-point value))))

; Points and segments of space make a 3D picture.
(define is-in-space
  (function (value)
    (or (is-space-point value) (and (is-call-to 'segment value) (is-space-point (get-second value))))))
(define drawn-digits 15)

; ---- Shapes as text ----

; The formatters call these two for any shape, see formatter.lisp and latex.lisp.
(define format-shape
  (function (shape) (format-shape-with shape format-value format-math)))

(define format-latex-shape
  (function (shape) (format-shape-with shape format-latex-name format-latex)))

(define format-shape-with
  (function (shape format-kind format-part)
    (define parts
      (if (is-call-to 'line shape) (list (build-line-equation shape))
      (if (is-call-to 'circle shape) (list (get-second shape) (build-square-root (get-third shape)))
          (rest shape))))
    (join-texts (format-kind (first shape)) "(" (join-with ", " (map-items format-part parts)) ")")))

; What the legend says: an equation for lines and circles, the area for polygons. Returns
; (text latex), and empty texts for a point.
(define describe-legend
  (function (shape)
    (if (is-drawn-point shape) '("" "")
    (if (is-call-to 'polygon shape)
        (do (define area (shorten-formula (math:area shape)))
            (list (join-texts "polygon, area " (format-math area))
                  (join-texts "\\text{polygon, area }" (format-latex area))))
    (if (or (is-call-to 'segment shape) (is-call-to 'ray shape))
        (do (define kind (format-value (first shape))) (list kind (format-latex-text kind)))
        (do (define exact (if (is-comparison shape) shape (math:simplify (math:equation shape))))
            (define equation
              (if (and (is-call-to 'line shape) (> (count-items (format-math exact)) longest-legend))
                  (approximate-formula (build-line-equation (prepend 'line (map-items convert-to-decimal (rest shape)))) legend-digits)
                  (shorten-formula exact)))
            (list (format-math equation) (format-latex equation))))))))

(define longest-legend 45)
(define legend-digits 4)

; Roots can make an exact equation very long. The legend then shows decimals.
(define shorten-formula
  (function (value)
    (if (<= (count-items (format-math value)) longest-legend) value
        (approximate-formula value legend-digits))))

(define longest-legend-list 3)

; One text for a whole list: "y == 1, x == 2", or "8 rays and segments".
(define describe-group-legend
  (function (values)
    (define shapes (keep-items (function (value) (not (is-drawn-point value))) values))
    (if (is-empty shapes) '("" "")
    (if (<= (count-items shapes) longest-legend-list)
        (do (define legends (remove-repeats (map-items describe-legend shapes)))
            (list (join-with ", " (map-items first legends)) (join-with ",\\; " (map-items get-second legends))))
        (do (define kinds (remove-repeats (map-items name-drawn-kind shapes)))
            (define text
              (join-texts (format-value (count-items shapes)) " "
                (join-with " and " (map-items (function (kind) (join-texts kind "s")) kinds))))
            (list text (format-latex-text text)))))))

(define remove-repeats
  (function (items)
    (reverse-items
      (fold-items (function (kept item) (if (contains-item kept item) kept (prepend item kept))) '() items))))

(define name-drawn-kind
  (function (value)
    (if (is-drawn-point value) "point" (if (is-comparison value) "curve" (format-value (first value))))))

; ---- Items ----

(define convert-to-decimal
  (function (formula)
    (define number (if (is-number formula) formula (approximate-formula formula drawn-digits)))
    (if (not (is-number number)) (fail "draw needs real numbers, got" (format-math formula)))
    number))

(define convert-point-to-decimals
  (function (point) (map-items convert-to-decimal (rest point))))

(define check-drawn-unknowns
  (function (value allowed)
    (define extra (keep-items (function (name) (not (contains-item allowed name))) (list-variables value)))
    (if (not (is-empty extra))
        (fail (join-texts "draw needs numbers, and " (format-math value) " holds the unknown "
                          (format-math (first extra)) ". Give it a value")))))

; The fields of one shape after its "shape".
(define describe-coordinates
  (function (value)
    (define points (function () (map-items convert-point-to-decimals (rest value))))
    (if (is-drawn-point value) (list "at" (convert-point-to-decimals value))
    (if (is-call-to 'line value)
        (list "a" (convert-to-decimal (get-line-a value)) "b" (convert-to-decimal (get-line-b value))
              "c" (convert-to-decimal (get-line-c value)))
    (if (is-call-to 'segment value) (list "from" (first (points)) "to" (get-second (points)))
    (if (is-call-to 'ray value) (list "from" (first (points)) "through" (get-second (points)))
    (if (is-call-to 'circle value)
        (list "center" (convert-point-to-decimals (get-second value))
              "radius" (convert-to-decimal (build-square-root (get-third value))))
    (if (is-call-to 'polygon value) (list "points" (points))
        (list "formula" (subtract (get-second value) (get-third value)))))))))))

(define describe-drawn-item
  (function (value group label legend)
    (check-drawn-unknowns value (if (is-comparison value) '(x y) '()))
    (join-lists
      (list 'json-object "shape" (name-drawn-kind value) "group" group
            "label" (if (= label nothing) nothing (format-value label))
            "text" (if (is-drawn-point value) "" (first legend))
            "latex" (if (is-drawn-point value) "" (get-second legend)))
      (describe-coordinates value))))

; ---- draw ----

; draw(a) arrives as (named a value), see translate-drawn-argument. Lists give all their items.
(define list-drawn-values
  (function (value)
    (if (or (is-drawn-point value) (is-shape value)) (list value)
    (if (and (is-call-to '== value) (is-formula (get-second value)) (is-formula (get-third value))) (list value)
    (if (is-math-list value)
        (fold-items (function (found item) (join-lists found (list-drawn-values item))) '() (rest value))
        (fail "draw expects points, shapes and equations in x and y, got" (format-math value)))))))

(define build-geometry-picture
  (function (arguments)
    (define group -1)
    (define texts '())
    (define drawn-values '())
    (define items
      (fold-items
        (function (found argument)
          (set group (+ group 1))
          (define is-named (is-call-to 'named argument))
          (define value (if is-named (get-third argument) argument))
          (define label (if (and is-named (is-drawn-point value)) (get-second argument) nothing))
          (define drawn (list-drawn-values value))
          (set drawn-values (join-lists drawn-values drawn))
          (map-items (function (item) (check-drawn-unknowns item (if (is-comparison item) '(x y) '()))) drawn)
          (define legend (describe-group-legend drawn))
          (set texts (prepend (describe-group-text drawn label legend) texts))
          (join-lists found
            (map-items (function (item) (describe-drawn-item item group label legend)) drawn)))
        '() arguments))
    (if (is-empty items) (fail "draw has nothing to show: write points or shapes, like draw(circle([0, 0], 1))"))
    (if (> (count-items items) maximum-drawn-items)
        (fail "draw shows up to" maximum-drawn-items "shapes at once"))
    (define filled (keep-items (function (text) (not (= text ""))) (reverse-items texts)))
    (define in-space (count-items (keep-items is-in-space drawn-values)))
    (if (and (> in-space 0) (< in-space (count-items drawn-values)))
        (fail "draw shows shapes of the plane or of space, not both: give every point 3 coordinates, or 2"))
    (list 'picture
      (list 'json-object "kind" "geometry" "text" (join-texts "geometry: " (join-with ", " filled)) "items" items
            "space" (> in-space 0)))))

(define longest-point-list 8)

; What the terminal and the assistant read about one argument of draw.
(define describe-group-text
  (function (values label legend)
    (define points (keep-items is-drawn-point values))
    (define format-drawn-point
      (function (point)
        (join-texts (if (= label nothing) "point" (format-value label)) " ("
          (join-with ", " (map-items format-drawn-number (convert-point-to-decimals point))) ")")))
    (define shown
      (if (> (count-items points) longest-point-list)
          (list (join-texts (format-value (count-items points)) " points"))
          (map-items format-drawn-point points)))
    (join-with ", "
      (if (= (first legend) "") shown (prepend (first legend) shown)))))

(define format-drawn-number
  (function (number) (format-value (if (is-integer number) number (approximate-formula number 6)))))

(document 'draw "Geometry" "draw(shapes...)" "Draws points, lines, circles, polygons and equations in x and y, in the same scale both ways. A point given by its name, like draw(a), shows that name, and can be dragged when the notebook says a = [0, 0]."
  '(("shapes..." "points, shapes, equations, or lists of them"))
  "a = [0, 0]; b = [4, 0]; c = [1, 3]; draw(polygon(a, b, c), circle(a, b, c), a, b, c)")

(define math:draw (function (arguments) (build-geometry-picture arguments)))

; A shape with unknowns cannot be drawn, so it shows as text.
(define show-shape
  (function (shape)
    (if (is-empty (list-variables shape)) (build-geometry-picture (list shape))
        (list 'formula (format-shape shape) (format-latex-shape shape)))))

(map-items (function (kind) (register-picture-maker kind show-shape)) shape-kinds)
