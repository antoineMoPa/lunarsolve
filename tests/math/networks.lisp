; networks: train_network gives a formula close to what it learned, the same one each time.
(group "training")
(math "unknown x, y, q1, q2")
(math "net = train_network(sin(x), [x], [[-3, 3]], 4)\nnetwork_error(net, sin(x), [x], [[-3, 3]])[1] < 1/100" "true")
(math "network_error(net, sin(x), [x], [[-6, 6]])[2] > 1/10" "true")
(math "train_network(sin(x), [x], [[-3, 3]], 4) == net" "true")
(math "size(train_network([x + y, x*y], [x, y], [[0, 1], [0, 1]], 3))" "[2]")
(math "wide = train_network(1000*x + 5000, [x], [[2000, 3000]], 2)\nnetwork_error(wide, 1000*x + 5000, [x], [[2000, 3000]])[1] < 2000" "true")

(group "backwards")
(math "unknown x, y, q1, q2")
(math "f = [2*cos(q1) + cos(q1 + q2), 2*sin(q1) + sin(q1 + q2)]\nr = [[-0.3, 1.9], [0.2, 2.6]]\nnet = train_network(f, [q1, q2], r, 12)\nq = inverse_kinematics(net, [q1, q2], [1, 2], [0.8, 1.2])\nabs(q[1] - 0.6435) + abs(q[2] - 1.5708) < 1/20" "true")

(group "messages")
(math "unknown x, y, q1, q2")
(math "train_network(sin(x), [x], [[3, -3]], 4)" "train_network needs ranges that start below their end, got [3, -3]")
(math "train_network(sin(x), [x], [[-3, 3], [0, 1]], 4)" "train_network needs one range per unknown, like [[-1, 1], [0, 2]], got [[-3, 3], [0, 1]]")
(math "train_network(sin(x), [x], [[-3, 3]], 100)" "train_network needs a number of neurons from 1 to 32, got 100")
