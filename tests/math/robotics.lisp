; robotics: Denavit-Hartenberg transforms, inverse kinematics with pinv, and arms drawn in 3D.
(group "transforms")
(math "unknown q, q1, q2, q3, d3")
(math "dh(q, 1, 2, pi/2)" "[[cos(q), 0, sin(q), 2*cos(q)], [sin(q), 0, -cos(q), 2*sin(q)], [0, 1, 0, 1], [0, 0, 0, 1]]")
(math "dh(0, 0, 1, 0)" "[[1, 0, 0, 1], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]")
(math "dh(pi/2, 0, 2, 0)*dh(pi/2, 0, 1, 0)" "[[-1, 0, 0, -1], [0, -1, 0, 2], [0, 0, 1, 0], [0, 0, 0, 1]]")

(group "inverse kinematics")
(math "unknown q, q1, q2, q3, d3")
(math "inverse_kinematics([cos(q1) + cos(q1 + q2), sin(q1) + sin(q1 + q2)], [q1, q2], [1, 1])" "[0, 1.570796327]")
(math "T = dh(q1, 1, 0, pi/2)*dh(q2, 0, 2, 0)*dh(q3, 0, 3/2, 0)\nq = inverse_kinematics(T, [q1, q2, q3], [1, 1, 2])\nq[1]" "0.7853981634")
(math "T = dh(q1, 1, 3/2, 0)*dh(q2, 0, 6/5, pi)*dh(0, d3, 0, 0)\ninverse_kinematics(T, [q1, q2, d3], [1, 2, 1/2])[3]" "0.5")
(math "T = dh(q1, 1, 0, pi/2)*dh(q2, 0, 2, 0)*dh(q3, 0, 3/2, 0)\nsize(ik_steps(T, [q1, q2, q3], [1, 1, 2]))" "[8, 3]")
(math "ik_steps([cos(q1), sin(q1)], [q1], [0, 1], [0])[1]" "[0]")
(math "inverse_kinematics([cos(q1) + cos(q1 + q2), sin(q1) + sin(q1 + q2)], [q1, q2], [3, 0])"
  "inverse_kinematics: the target is out of reach, the closest pose found misses it by 1.001384077. draw(arm(links, joints, ik_steps(...)), target) shows it")
(math "inverse_kinematics([cos(q1), sin(q1)], [q1, q2], [1, 2, 3])" "inverse_kinematics needs the target as a vector of 2 numbers, got [1, 2, 3]")
(math "inverse_kinematics(q1, [q1], [1])" "inverse_kinematics needs a 4x4 transform like T1*T2*T3, or the position as a vector, got value q1")

(group "arms as shapes")
(math "unknown q, q1, q2, q3, d3")
(math "arm([dh(q1, 1, 0, pi/2), dh(q2, 0, 2, 0)], [q1, q2], [0, 0])"
  "[segment([0, 0, 0], [0, 0, 1]), segment([0, 0, 1], [2, 0, 1]), [0, 0, 0], [0, 0, 1], [2, 0, 1]]")
(math "length(arm([dh(q1, 1, 3/2, 0), dh(q2, 0, 1, 0)], [q1, q2], [[0, 0], [pi/2, 0]]))" "12")
(math "arm([dh(q1, 1, 0, 0)], [q1], [1, 2])" "arm needs 1 joint values, as a vector, or as rows like ik_steps gives, got [1, 2]")

(group "draw in space")
(math "draw([0, 0, 0], segment([0, 0, 0], [1, 2, 3]))" "geometry: point (0, 0, 0), segment")
(math "draw([1, 2, 3], [1, 2])" "draw shows shapes of the plane or of space, not both: give every point 3 coordinates, or 2")
(math "segment([1, 2, 3], [1, 2, 3])" "segment needs two different points, got [1, 2, 3] twice")
