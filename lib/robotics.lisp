; Robot arms: Denavit-Hartenberg transforms, inverse kinematics with the pseudo-inverse of the
; Jacobian, and arm(...), the joints and links as points and segments of space that draw shows.

(define arm-digits 15)
(define ik-tolerance 1/10000000000)
(define ik-reach-tolerance 1/1000000)
(define ik-iterations 100)
; The largest joint move of one step, so that a step near a singular pose does not fly away.
(define ik-largest-step 1/2)
(define ik-first-angle 1/2)
(define ik-stalled-steps 8)
; Below this, an entry of the Jacobian counts as 0: pinv then sees the true rank.
(define ik-zero 1/1000000000000)

; ---- Transforms ----

(document 'dh "Robotics" "dh(theta, d, a, alpha)"
  "The Denavit-Hartenberg transform of one link: turn theta about z, slide d along z, slide a along the new x, turn alpha about it. The product T1*T2*T3 of the links is the pose of the end effector: forward kinematics."
  '(("theta" "the joint angle, an unknown for a revolute joint")
    ("d" "the offset along the joint axis z, an unknown for a prismatic joint")
    ("a" "the link length")
    ("alpha" "the twist between this joint axis and the next"))
  "unknown q; dh(q, 1, 2, pi/2)")

(define math:dh
  (function (theta d a alpha)
    (define c (math:cos theta))
    (define s (math:sin theta))
    (define ca (math:cos alpha))
    (define sa (math:sin alpha))
    (build-matrix
      (list (list c (multiply -1 (multiply s ca)) (multiply s sa) (multiply a c))
            (list s (multiply c ca) (multiply -1 (multiply c sa)) (multiply a s))
            (list 0 sa ca d)
            (list 0 0 0 1)))))

; The end effector position: [x, y, z] of a 4x4 transform, or the formulas of a vector.
(define read-arm-position
  (function (name position)
    (if (and (is-matrix position) (= (count-matrix-rows position) 4) (= (count-matrix-columns position) 4))
        (map-items (function (row) (get-item-at row 3)) (remove-item-at (get-matrix-rows position) 3))
    (if (is-vector position) (rest position)
        (fail name "needs a 4x4 transform like T1*T2*T3, or the position as a vector, got"
              (describe-shape position))))))

(define read-arm-numbers
  (function (name what value size)
    (if (not (and (is-vector value) (= (count-vector-items value) size)))
        (fail name "needs" what "as a vector of" size "numbers, got" (format-math value)))
    (map-items (function (item) (read-numeric-argument name what item)) (rest value))))

; ---- Numbers at a pose ----

; Each formula at each pose: floats over the poses. poses holds one list of joint values per pose.
(define evaluate-over-poses
  (function (formula joints poses)
    (define per-joint (transpose-rows poses))
    (map-formula-over-vectors formula joints (map-items (function (values) (floats (build-list values))) per-joint))))

(define evaluate-at-pose
  (function (name formula joints pose)
    (define value (floats-get-decimal (evaluate-over-poses formula joints (list pose)) 0 arm-digits))
    (if (= value nothing) (fail name "found a value that is not finite at the joints" (format-math (build-list pose))))
    (if (< (find-absolute-number value) ik-zero) 0 value)))

; ---- Inverse kinematics ----

(define measure-length
  (function (items) (approximate-formula (raise (sum-items (map-items (function (v) (* v v)) items)) 1/2) arm-digits)))

; Newton steps on position(q) = target: q <- q + pinv(J(q)) * (target - position(q)).
; Returns the poses, from the start to the last one, and the distance left at the last one.
(define find-ik-steps
  (function (name arguments)
    (define size (count-items arguments))
    (if (or (< size 3) (> size 4)) (fail name "needs position, joints, target and an optional start"))
    (define position (first arguments))
    (define joints (get-second arguments))
    (define target (get-third arguments))
    (define start (if (= size 4) (get-item-at arguments 3) nothing))
    (define names (expect-unknowns name joints))
    (define formulas (read-arm-position name position))
    (define goal (read-arm-numbers name "the target" target (count-items formulas)))
    (define pose
      (if (= start nothing) (map-items (function (joint) ik-first-angle) names)
          (read-arm-numbers name "the start" start (count-items names))))
    (define jacobian-rows (get-matrix-rows (math:jacobian (build-list formulas) joints)))
    (define poses (list pose))
    (define distance 0)
    (define best nothing)
    (define stalled 0)
    (define iteration 0)
    (define is-done false)
    (while (not is-done)
      (define reached (map-items (function (formula) (evaluate-at-pose name formula names pose)) formulas))
      (define miss (combine-items - goal reached))
      (set distance (measure-length miss))
      ; Out of reach, the distance stops shrinking: a few steps more cannot help.
      (if (or (= best nothing) (< distance (* best 999/1000)))
          (do (set best distance) (set stalled 0))
          (set stalled (+ stalled 1)))
      (if (or (< distance ik-tolerance) (>= iteration ik-iterations) (>= stalled ik-stalled-steps))
          (set is-done true)
          (do
            (define slopes
              (map-items (function (row) (map-items (function (formula) (evaluate-at-pose name formula names pose)) row))
                         jacobian-rows))
            (define step
              (map-items first
                (multiply-matrix-rows (get-matrix-rows (math:pinv (build-matrix slopes)))
                                      (map-items list miss))))
            (define step-length (measure-length step))
            (define shrink (if (> step-length ik-largest-step) (/ ik-largest-step step-length) 1))
            (set pose (combine-items (function (q dq) (+ q (* shrink dq))) pose step))
            (set poses (join-lists poses (list pose)))
            (set iteration (+ iteration 1)))))
    (list poses distance)))

; Rounding noise like 1.9e-17 shows as 0.
(define round-arm-value
  (function (value) (if (< (find-absolute-number value) ik-zero) 0 (approximate-formula value numeric-digits))))

(document 'ik_steps "Robotics" "ik_steps(position, joints, target, start)"
  "The poses that inverse kinematics goes through, one row each: from the start, each step adds pinv(J)*(target - position), with J the Jacobian of the position. draw(arm(links, joints, steps)) shows them."
  '(("position" "the end effector, as a 4x4 transform T1*T2*T3, or as a vector [x, y, z]")
    ("joints" "the unknowns of the joints, like [q1, q2, q3]")
    ("target" "where the end effector should go, like [1, 2, 1]")
    ("start" "the first joint values. Optional: 1/2 for each joint"))
  "unknown q1, q2; ik_steps([cos(q1) + cos(q1 + q2), sin(q1) + sin(q1 + q2)], [q1, q2], [1, 1])")

(define math:ik_steps
  (function (arguments)
    (define found (find-ik-steps "ik_steps" arguments))
    (build-matrix (map-items (function (pose) (map-items round-arm-value pose)) (first found)))))

(document 'inverse_kinematics "Robotics" "inverse_kinematics(position, joints, target, start)"
  "The joint values that put the end effector on the target, as decimals: Newton steps with the pseudo-inverse of the Jacobian. With more joints than coordinates, each step is the smallest move."
  '(("position" "the end effector, as a 4x4 transform T1*T2*T3, or as a vector [x, y, z]")
    ("joints" "the unknowns of the joints, like [q1, q2, q3]")
    ("target" "where the end effector should go, like [1, 2, 1]")
    ("start" "the first joint values, to choose among the poses that reach. Optional: 1/2 for each joint"))
  "unknown q1, q2; inverse_kinematics([cos(q1) + cos(q1 + q2), sin(q1) + sin(q1 + q2)], [q1, q2], [1, 1])")

(define math:inverse_kinematics
  (function (arguments)
    (define found (find-ik-steps "inverse_kinematics" arguments))
    (define distance (get-second found))
    (if (> distance ik-reach-tolerance)
        (fail "inverse_kinematics: the target is out of reach, the closest pose found misses it by"
              (join-texts (format-math (round-arm-value distance)) ". draw(arm(links, joints, ik_steps(...)), target) shows it")))
    (build-list (map-items round-arm-value (last-item (first found))))))

(define last-item (function (items) (first (reverse-items items))))

; ---- Shapes ----

(define read-arm-links
  (function (links)
    (if (not (and (is-math-list links) (not (is-empty (rest links)))))
        (fail "arm needs its links as a list of 4x4 transforms, like [dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0)]"))
    (map-items
      (function (link)
        (if (not (and (is-matrix link) (= (count-matrix-rows link) 4) (= (count-matrix-columns link) 4)))
            (fail "arm needs each link as a 4x4 transform like dh(q, d, a, alpha), got" (describe-shape link)))
        (get-matrix-rows link))
      (rest links))))

; One pose as a vector, or poses as the rows of a matrix like ik_steps gives.
(define read-arm-poses
  (function (angles size)
    (define rows (if (is-matrix angles) (get-matrix-rows angles) (if (is-vector angles) (list (rest angles)) nothing)))
    (if (or (= rows nothing) (has-item (function (row) (not (= (count-items row) size))) rows))
        (fail "arm needs" size "joint values, as a vector, or as rows like ik_steps gives, got" (format-math angles)))
    (map-items (function (row) (map-items (function (value) (read-numeric-argument "arm" "a joint value" value)) row)) rows)))

;  The frames of the base and of each link, at each pose: per pose, a list of (origin z-axis), each [x, y, z].
(define find-arm-frames
  (function (links names poses)
    (define product nothing)
    (define read-column
      (function (rows column) (map-items (function (row) (evaluate-over-poses (get-item-at row column) names poses)) (remove-item-at rows 3))))
    (define per-link
      (map-items
        (function (rows)
          (set product (if (= product nothing) rows (multiply-matrix-rows product rows)))
          (list (read-column product 3) (read-column product 2)))
        links))
    (define pick (function (coordinates pose) (map-items (function (values) (round-arm-coordinate (floats-get-decimal values pose arm-digits))) coordinates)))
    (map-items
      (function (pose)
        (prepend (list '(0 0 0) '(0 0 1))
          (map-items (function (link) (list (pick (first link) pose) (pick (get-second link) pose))) per-link)))
      (count-to (count-items poses)))))

(define round-arm-coordinate
  (function (value)
    (if (= value nothing) (fail "arm found a position that is not finite"))
    (if (< (find-absolute-number value) ik-zero) 0 value)))

(document 'arm "Robotics" "arm(links, joints, angles)"
  "The arm at these joint values, as shapes for draw: a point at each joint and a segment along each link. With the rows of ik_steps, every pose that inverse kinematics went through."
  '(("links" "the transforms of the links, like [dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0)]")
    ("joints" "the unknowns of the joints, like [q1, q2]")
    ("angles" "the joint values, or the rows of ik_steps"))
  "unknown q1, q2; draw(arm([dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0)], [q1, q2], [pi/4, pi/6]))")

(define math:arm
  (function (links joints angles)
    (define names (expect-unknowns "arm" joints))
    (define poses (read-arm-poses angles (count-items names)))
    (define shapes '())
    (define add-segment
      (function (from to) (if (not (= from to)) (set shapes (prepend (list 'segment (build-list from) (build-list to)) shapes)))))
    (map-items
      (function (frames)
        (define previous nothing)
        (map-items
          (function (frame)
            (define origin (first frame))
            (if (not (= previous nothing))
                (do
                  ; Denavit-Hartenberg: along the joint axis z first (d), then across to the next joint (a).
                  (define start (first previous))
                  (define axis (get-second previous))
                  (define along (sum-items (combine-items * axis (combine-items - origin start))))
                  (define elbow (map-items round-arm-coordinate (combine-items (function (p z) (+ p (* along z))) start axis)))
                  (add-segment start elbow)
                  (add-segment elbow origin)))
            (set previous frame))
          frames)
        (set shapes (join-lists (reverse-items (map-items (function (frame) (build-list (first frame))) frames)) shapes)))
      (find-arm-frames (read-arm-links links) names poses))
    (build-list (reverse-items shapes))))
