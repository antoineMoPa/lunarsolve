; Vectors like vec3(1, 2, 3), their components like v.x, and the 4x4 matrices that move points of
; space: translation, scaling, rotations, and transform_matrix, which puts the three together.
;
; A vector is a plain list. A 4x4 transform works on [x, y, z, 1]: transform_point adds the 1.

(load "shapes.lisp")

; ---- Components ----

(define component-names '("x" "y" "z" "w"))

; v.x is an item, and v.xy a shorter vector.
(define get-vector-components
  (function (vector letters)
    (define names (split-characters letters))
    (if (has-item (function (name) (not (contains-item component-names name))) names)
        (fail (join-texts "a vector has the components x, y, z and w, not ." letters)))
    (if (not (is-vector vector))
        (fail (join-texts "." letters " needs a vector, got") (describe-shape vector)))
    (define items
      (map-items
        (function (name)
          (define position (find-component-position name))
          (if (>= position (count-vector-items vector))
              (fail (join-texts "a " (describe-shape vector) " has no component ." name)))
          (get-item-at (rest vector) position))
        names))
    (if (is-empty (rest items)) (first items) (build-list items))))

(define split-characters
  (function (text)
    (map-items (function (position) (get-character text position)) (count-to (count-items text)))))

(define find-component-position
  (function (name)
    (define position 0)
    (define names component-names)
    (while (not (= (first names) name))
      (set names (rest names))
      (set position (+ position 1)))
    position))

; ---- Building vectors ----

; Numbers and shorter vectors in a row: vec4([1, 2, 3], 1) is [1, 2, 3, 1].
(define read-components
  (function (name arguments size)
    (define items
      (fold-items
        (function (found argument)
          (join-lists found (if (is-vector argument) (rest argument) (list (expect-formula argument)))))
        '() arguments))
    (if (not (= (count-items items) size))
        (fail name "needs" size "components, got" (count-items items)))
    items))

(document 'vec2 "Vectors" "vec2(x, y)" "A vector of 2 items, the same as [x, y]."
  '(("x, y" "numbers, formulas or shorter vectors"))
  "vec2(3, 4)")

(define math:vec2 (function (arguments) (build-list (read-components "vec2" arguments 2))))

(document 'vec3 "Vectors" "vec3(x, y, z)" "A vector of 3 items, the same as [x, y, z]. v.x, v.y and v.z read them, and v.xy gives the first two."
  '(("x, y, z" "numbers, formulas or shorter vectors, like vec3([1, 2], 3)"))
  "v = vec3(1, 2, 3); v.x + v.z")

(define math:vec3 (function (arguments) (build-list (read-components "vec3" arguments 3))))

(document 'vec4 "Vectors" "vec4(x, y, z, w)" "A vector of 4 items, the same as [x, y, z, w]. For a 4x4 transform, w is 1 for a point and 0 for a direction."
  '(("x, y, z, w" "numbers, formulas or shorter vectors, like vec4([1, 2, 3], 1)"))
  "v = vec4([1, 2, 3], 1); v.xyz")

(define math:vec4 (function (arguments) (build-list (read-components "vec4" arguments 4))))

(document 'normalize "Vectors" "normalize(v)" "The vector of length 1 that points the same way: v/norm(v)."
  '(("v" "a vector other than 0"))
  "normalize([3, 4])")

(define math:normalize
  (function (v)
    (define length (math:norm (expect-vector "normalize" v)))
    (if (= length 0) (fail "normalize needs a vector other than 0: it points nowhere"))
    (divide v length)))

; ---- 4x4 transforms ----

(define is-transform
  (function (value) (and (is-square-matrix value) (= (count-matrix-rows value) 4))))

(define build-diagonal-matrix
  (function (items)
    (build-matrix
      (combine-items (function (item row) (map-items (function (entry) (multiply item entry)) row))
        items (make-identity-rows (count-items items))))))

; Adds the last row and column of a 4x4 transform to 3 rows of 3.
(define build-transform
  (function (rows position)
    (build-matrix
      (join-lists (combine-items (function (row shift) (join-lists row (list shift))) rows position)
                  (list '(0 0 0 1))))))

(define build-translation (function (position) (build-transform (make-identity-rows 3) position)))

(document 'translation "Vectors" "translation(x, y, z)" "The 4x4 matrix that moves points by [x, y, z]."
  '(("x, y, z" "how far to go, as 3 formulas or as one vector"))
  "translation(1, 2, 3)")

(define math:translation
  (function (arguments) (build-translation (read-components "translation" arguments 3))))

(define build-scaling (function (factors) (build-diagonal-matrix (join-lists factors '(1)))))

; One factor counts for the three axes.
(define read-scale-factors
  (function (name arguments)
    (if (and (= (count-items arguments) 1) (is-formula (first arguments)))
        (make-row-of 3 (first arguments))
        (read-components name arguments 3))))

(document 'scaling "Vectors" "scaling(x, y, z)" "The 4x4 matrix that stretches space along each axis. scaling(2) doubles everything."
  '(("x, y, z" "the factor of each axis, as 3 formulas or as one vector. A single number is for all three"))
  "scaling(2, 2, 1)")

(define math:scaling (function (arguments) (build-scaling (read-scale-factors "scaling" arguments))))

(document 'rotation_x "Vectors" "rotation_x(angle)" "The 4x4 matrix that turns space about the x axis, from y towards z."
  '(("angle" "in radians, like pi/3"))
  "rotation_x(pi/2)")

(define math:rotation_x (function (angle) (math:rotation '([] 1 0 0) angle)))

(document 'rotation_y "Vectors" "rotation_y(angle)" "The 4x4 matrix that turns space about the y axis, from z towards x."
  '(("angle" "in radians, like pi/3"))
  "rotation_y(pi/2)")

(define math:rotation_y (function (angle) (math:rotation '([] 0 1 0) angle)))

(document 'rotation_z "Vectors" "rotation_z(angle)" "The 4x4 matrix that turns space about the z axis, from x towards y."
  '(("angle" "in radians, like pi/3"))
  "unknown a; rotation_z(a)")

(define math:rotation_z (function (angle) (math:rotation '([] 0 0 1) angle)))

(document 'rotation "Vectors" "rotation(axis, angle)" "The 4x4 matrix that turns space about an axis through the origin, counterclockwise when the axis points at you."
  '(("axis" "a vector of 3 items, of any length")
   ("angle" "in radians, like pi/3"))
  "rotation([1, 1, 1], 2*pi/3)")

(define math:rotation
  (function (axis angle) (build-transform (build-rotation-rows "rotation" axis angle) '(0 0 0))))

; The formula of Rodrigues, 3 rows of 3: cos*I + (1 - cos)*a*a^T + sin*[a]x, with a of length 1.
(define build-rotation-rows
  (function (name axis angle)
    (if (not (is-space-point axis))
        (fail name "needs an axis like [0, 0, 1], got" (format-math axis)))
    (define items (rest axis))
    (define squared-length (tidy-formula (multiply-and-sum items items)))
    (if (= squared-length 0) (fail name "needs an axis other than [0, 0, 0]"))
    (define cosine (math:cos angle))
    (define along (divide (subtract 1 cosine) squared-length))
    (define across (divide (math:sin angle) (math:sqrt squared-length)))
    (define x (multiply across (first items)))
    (define y (multiply across (get-second items)))
    (define z (multiply across (get-third items)))
    (define turn-rows
      (list (list 0 (multiply -1 z) y) (list z 0 (multiply -1 x)) (list (multiply -1 y) x 0)))
    (combine-items
      (function (item pair)
        (combine-items
          (function (other parts)
            (tidy-formula
              (add (add (multiply cosine (first parts)) (multiply along (multiply item other)))
                   (get-second parts))))
          items (combine-items list (first pair) (get-second pair))))
      items (combine-items list (make-identity-rows 3) turn-rows))))

; A rotation matrix, or the angles about x, y and z, turned in this order.
(define read-rotation
  (function (value)
    (if (is-transform value) value
    (if (and (is-square-matrix value) (= (count-matrix-rows value) 3))
        (build-transform (get-matrix-rows value) '(0 0 0))
    (if (is-space-point value)
        (multiply (math:rotation_z (get-item-at value 3))
                  (multiply (math:rotation_y (get-third value)) (math:rotation_x (get-second value))))
        (fail "transform_matrix needs its rotation as [x, y, z] angles or as a matrix like rotation([0, 0, 1], pi/2), got"
              (describe-shape value)))))))

(document 'transform_matrix "Vectors" "transform_matrix(position, rotation, scale)"
  "The 4x4 matrix that scales, then turns, then moves: translation*rotation*scaling. transform_point applies it to a point."
  '(("position" "where the origin goes, like [1, 2, 3]")
   ("rotation" "the angles [x, y, z] about each axis, x first, or a matrix like rotation(axis, angle). Optional: no turn")
   ("scale" "one factor, or one per axis like [2, 2, 1]. Optional: 1"))
  "transform_matrix([1, 2, 3], [0, 0, pi/2], 2)")

(define math:transform_matrix
  (function (arguments)
    (define size (count-items arguments))
    (if (or (< size 1) (> size 3)) (fail "write transform_matrix(position, rotation, scale)"))
    (define move (build-translation (read-components "the position of transform_matrix" (list (first arguments)) 3)))
    (define turned (if (> size 1) (multiply move (read-rotation (get-second arguments))) move))
    (if (< size 3) turned
        (multiply turned
          (build-scaling (read-scale-factors "the scale of transform_matrix" (list (get-third arguments))))))))

(document 'transform_point "Vectors" "transform_point(matrix, point)" "Where a 4x4 transform puts a point: the [x, y, z] of matrix*[x, y, z, 1], divided by w when it is not 1."
  '(("matrix" "a 4x4 transform, like transform_matrix(...) or translation(1, 2, 3)*rotation_z(pi/2)")
   ("point" "a point [x, y, z], or a list of them"))
  "transform_point(translation(1, 2, 3)*rotation_z(pi/2), [1, 0, 0])")

(define math:transform_point
  (function (matrix point)
    (if (not (is-transform matrix))
        (fail "transform_point needs a 4x4 matrix first, got" (describe-shape matrix)))
    (if (is-space-point point) (apply-transform matrix point)
    (if (and (is-matrix point) (= (count-matrix-columns point) 3))
        (build-list (map-items (function (row) (apply-transform matrix row)) (rest point)))
        (fail "transform_point needs a point like [1, 2, 3], or a list of them, got" (describe-shape point))))))

(define apply-transform
  (function (matrix point)
    (define moved (map-items tidy-formula (rest (multiply matrix (join-lists point '(1))))))
    (define w (get-item-at moved 3))
    (if (= w 0) (fail "transform_point: this matrix sends" (format-math point) "to infinity"))
    (define place (build-list (remove-item-at moved 3)))
    (if (= w 1) place (tidy-point (divide place w)))))
