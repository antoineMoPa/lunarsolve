; Activation functions: relu leaky_relu sigmoid tanh softplus gelu silu (swish) elu erf step softmax.
;
; On exact numbers they return exact values when there is one: relu(-3) is 0, sigmoid(0) is 1/2.
; Otherwise the call stays as written: sigmoid(x). A list gets the function item by item.
; plot draws them with numbers on the way (crates/kernels/src/numeric.rs).

(define activation-names '(relu leaky_relu sigmoid tanh softplus gelu silu elu erf step))

; The value of the call when the arguments are exact numbers, or nothing.
(define find-exact-activation
  (function (name arguments)
    (define x (first arguments))
    (if (not (is-number x)) (return nothing))
    (if (= name 'relu) (return (if (> x 0) x 0)))
    (if (= name 'step) (return (if (< x 0) 0 1)))
    (if (= name 'leaky_relu) (return (if (>= x 0) x (multiply x (get-second arguments)))))
    (if (= name 'elu) (return (if (>= x 0) x nothing)))
    (if (not (= x 0)) (return nothing))
    (if (= name 'sigmoid) 1/2
    (if (= name 'softplus) (build-function-call 'ln (list 2))
        0))))

(define build-activation-call
  (function (name arguments)
    (define exact (find-exact-activation name arguments))
    (if (= exact nothing) (prepend name arguments) exact)))

; Lists and matrices: the function applies to each item.
(define apply-activation
  (function (name arguments)
    (define x (first arguments))
    (if (is-call-to '[] x)
        (build-list
          (map-items
            (function (item) (apply-activation name (prepend item (rest arguments))))
            (rest x)))
        (build-activation-call name (map-items expect-formula arguments)))))

(document 'relu "Activations" "relu(x)" "max(0, x). Also item by item on lists."
  '(("x" "a number, a formula or a list"))
  "relu(-3)")

(define math:relu
  (function (x)
    (define inside (find-inner-relu x))
    (if (= inside nothing) (apply-activation 'relu (list x)) (math:relu inside))))

; relu(relu(u) - 3) is relu(u - 3): the inner one changes nothing where the outer one is above 0.
(define find-inner-relu
  (function (formula)
    (if (not (and (is-call-to '+ formula) (= (count-items formula) 3))) (return nothing))
    (define shift (keep-items is-number (rest formula)))
    (define inner (keep-items (function (term) (is-call-to 'relu term)) (rest formula)))
    (if (or (is-empty shift) (is-empty inner) (> (first shift) 0)) nothing
        (add (get-second (first inner)) (first shift)))))
(document 'leaky_relu "Activations" "leaky_relu(x, a)" "x above 0, a*x below."
  '(("x" "a number, a formula or a list")
   ("a" "the slope below 0. Optional: 1/100"))
  "leaky_relu(-5)")

(define math:leaky_relu (function (x a) (apply-activation 'leaky_relu (list x a))))
(document 'sigmoid "Activations" "sigmoid(x)" "1/(1 + exp(-x))."
  '(("x" "a number, a formula or a list"))
  "sigmoid(0)")

(define math:sigmoid (function (x) (apply-activation 'sigmoid (list x))))
(document 'tanh "Functions" "tanh(x)" "The hyperbolic tangent. Also item by item on lists."
  '(("x" "a number, a formula or a list"))
  "tanh(0)")

(define math:tanh (function (x) (apply-activation 'tanh (list x))))
(document 'softplus "Activations" "softplus(x)" "ln(1 + exp(x))."
  '(("x" "a number, a formula or a list"))
  "softplus(0)")

(define math:softplus (function (x) (apply-activation 'softplus (list x))))
(document 'gelu "Activations" "gelu(x)" "x times the normal distribution up to x."
  '(("x" "a number, a formula or a list"))
  "approx(gelu(1))")

(define math:gelu (function (x) (apply-activation 'gelu (list x))))
(document 'silu "Activations" "silu(x)" "x*sigmoid(x). swish is the same."
  '(("x" "a number, a formula or a list"))
  "silu(0)")

(define math:silu (function (x) (apply-activation 'silu (list x))))
(document 'swish "Activations" "swish(x)" "x*sigmoid(x), like silu."
  '(("x" "a number, a formula or a list"))
  "swish(0)")

(define math:swish math:silu)
(document 'elu "Activations" "elu(x, a)" "x above 0, a*(exp(x) - 1) below."
  '(("x" "a number, a formula or a list")
   ("a" "the scale below 0. Optional: 1"))
  "elu(0)")

(define math:elu (function (x a) (apply-activation 'elu (list x a))))
(document 'erf "Activations" "erf(x)" "The error function."
  '(("x" "a number, a formula or a list"))
  "approx(erf(1))")

(define math:erf (function (x) (apply-activation 'erf (list x))))
(document 'step "Activations" "step(x)" "0 below zero, 1 from zero up. The derivative of relu."
  '(("x" "a number, a formula or a list"))
  "step(2)")

; 0 below zero, 1 from zero up. It is the derivative of relu.
(define math:step (function (x) (apply-activation 'step (list x))))

(document 'softmax "Activations" "softmax(list)" "exp of each item, divided by their sum."
  '(("list" "a list of numbers or formulas"))
  "softmax([0, 0])")

; [1, 2] -> [exp(1)/(exp(1) + exp(2)), exp(2)/(exp(1) + exp(2))]. A matrix goes row by row.
(define math:softmax
  (function (values)
    (define items (get-list-items values))
    (if (is-empty items) (fail "softmax expects a list with items"))
    (if (is-call-to '[] (first items))
        (build-list (map-items math:softmax items))
        (do
          (define exponentials
            (map-items
              (function (item) (build-function-call 'exp (list (expect-formula item))))
              items))
          (define total (fold-items add 0 exponentials))
          (build-list (map-items (function (item) (divide item total)) exponentials))))))

(set latex-functions
  (join-lists latex-functions
    '((relu "\\operatorname{relu}") (leaky_relu "\\operatorname{leaky\\_relu}")
      (sigmoid "\\sigma") (tanh "\\tanh") (softplus "\\operatorname{softplus}")
      (gelu "\\operatorname{gelu}") (silu "\\operatorname{silu}") (elu "\\operatorname{elu}")
      (erf "\\operatorname{erf}") (step "\\operatorname{step}"))))

(set protected-names
  (join-lists '(relu leaky_relu sigmoid tanh softplus gelu silu swish elu erf step softmax)
    protected-names))

; ---- Small neural networks, trained in the sheet ----
;
; train_network(formulas, unknowns, ranges, neurons) learns formulas from random examples, and gives
; back a formula: derive, plot, heatmap and inverse_kinematics work on it.

(define network-digits 9)
(define network-default-examples 500)
(define network-largest-examples 2000)
(define network-largest-neurons 32)
(define network-training-seed 1)
; network_error asks about other inputs than the ones of the training.
(define network-test-seed 1000)
(define network-test-count 1000)

; A 4x4 transform counts as its position [x, y, z], a formula alone as one output.
(define read-network-outputs
  (function (name value)
    (if (or (is-matrix value) (is-vector value)) (read-arm-position name value) (list (expect-formula value)))))

; One (start end) per unknown.
(define read-network-ranges
  (function (name ranges size)
    (if (not (and (is-matrix ranges) (= (count-matrix-rows ranges) size) (= (count-matrix-columns ranges) 2)))
        (fail name "needs one range per unknown, like [[-1, 1], [0, 2]], got" (format-math ranges)))
    (map-items
      (function (row)
        (define ends (map-items (function (end) (read-numeric-argument name "a range" end)) row))
        (if (>= (first ends) (get-second ends)) (fail name "needs ranges that start below their end, got" (format-math (build-list row))))
        ends)
      (get-matrix-rows ranges))))

(define read-network-count
  (function (name what value largest)
    (if (not (and (is-integer value) (> value 0) (<= value largest)))
        (fail name "needs" what "from 1 to" (join-texts (format-math largest) ",") "got" (format-math value)))
    value))

; One floats per unknown: random inputs in the ranges, the same ones each time.
(define draw-network-inputs
  (function (ranges count seed)
    (define next-seed seed)
    (map-items
      (function (range)
        (set next-seed (+ next-seed 1))
        (floats-add (first range) (floats-multiply (- (get-second range) (first range)) (random-floats count next-seed))))
      ranges)))

(define evaluate-over-inputs
  (function (formulas names inputs)
    (map-items (function (formula) (map-formula-over-vectors formula names inputs)) formulas)))

; weight*term + ... + bias, from a row of weights with the bias last.
(define build-weighted-sum
  (function (weights terms)
    (define index -1)
    (define total
      (fold-items
        (function (total term)
          (set index (+ index 1))
          (add total (multiply (floats-get-decimal weights index network-digits) term)))
        0 terms))
    (add total (floats-get-decimal weights (count-items terms) network-digits))))

; ---- Training ----
;
; Levenberg-Marquardt: each step solves (J^T*J + damping)*step = J^T*miss, with J the slopes of the
; outputs by the weights. The work runs on whole vectors of floats, one item per example:
;   - columns: every slope a weight can need, one after the other in one vector. For the weight of
;     input i in each neuron, x_i*(1 - tanh^2), for the bias of each neuron, 1 - tanh^2, then the
;     activity of each neuron, and 1. An output only scales the first ones by its own weights.
;   - gram: the products of every two columns, summed over the examples. J^T*J is made of them.
; The weights are one vector: those of input 1 for each neuron, of input 2..., the bias of each
; neuron, then for each output its weight of each neuron and its bias.

(define network-iterations 150)
; Training stops when this many steps together shrink the error by less than 1%.
(define network-stall-window 15)
; Pulls the weights toward 0, so that the network stays smooth between the examples.
(define network-decay 1/1000000)
(define network-smallest-damping 1/1000000000)
(define network-largest-damping 10000000000)

; A run of the notebook asks for the same network again: the last ones are kept, as (question network).
(define trained-networks '())
(define kept-networks 8)

(define read-float-sum (function (vector) (floats-get-decimal (floats-sum-groups vector (floats-count vector)) 0 17)))

; The vector copies times in a row, and each item size times in a row.
(define repeat-floats
  (function (vector copies)
    (define size (floats-count vector))
    (floats-select vector
      (floats-map (list '+ 'p (list '* (- 0 size) (list 'floor (list '* (list '+ 'p 1/2) (/ 1 size))))) 'p
                  (floats-range 0 1 (* size copies))))))
(define stretch-floats
  (function (vector size)
    (floats-select vector
      (floats-map (list 'floor (list '* (list '+ 'p 1/2) (/ 1 size))) 'p (floats-range 0 1 (* size (floats-count vector)))))))

; (scaled mean deviation): mean 0 and deviation 1 make the training work at any size of the numbers.
(define scale-network-column
  (function (column)
    (define count (floats-count column))
    (define mean (/ (read-float-sum column) count))
    (define centered (floats-subtract column mean))
    (define deviation (floats-get-decimal
      (floats-map '(^ v 1/2) 'v (floats-divide (floats-sum-groups (floats-multiply centered centered) count) count)) 0 17))
    ; A column that never changes keeps its size.
    (if (< deviation 1/1000000000000) (set deviation 1))
    (list (floats-divide centered deviation) mean deviation)))

; ((weights of each input..., bias) per neuron, (weight of each neuron..., bias) per output), as floats.
(define fit-network
  (function (inputs outputs neurons)
    (define scaled-inputs (map-items scale-network-column inputs))
    (define scaled-outputs (map-items scale-network-column outputs))
    (define example-count (floats-count (first inputs)))
    (define blocks (+ (count-items inputs) 1))
    (define hidden (* neurons blocks))
    (define width (+ neurons 1))
    (define size (+ hidden (* width (count-items outputs))))
    (define column-count (+ hidden width))
    (define ones (floats-range 1 0 example-count))
    (define decay (* network-decay example-count))
    (define wanted (map-items first scaled-outputs))
    ; Each input for every neuron, then 1 for the bias.
    (define spread-inputs
      (map-items (function (column) (repeat-floats column neurons)) (join-lists (map-items first scaled-inputs) (list ones))))
    (define spread-positions (stretch-floats (floats-range 0 1 neurons) example-count))
    (define tile-positions (repeat-floats (floats-range 0 1 example-count) column-count))
    (define get-block (function (weights index) (floats-slice weights (* index neurons) (* (+ index 1) neurons))))
    (define get-output-weights
      (function (weights index) (floats-slice weights (+ hidden (* index width)) (+ hidden (* (+ index 1) width)))))
    (define output-indices (count-to (count-items outputs)))
    ; Row r of the identity is a slice of this one.
    (define one-hot (floats-join (floats-range 0 0 (- size 1)) (floats 1) (floats-range 0 0 (- size 1))))

    ; (error activities misses) of these weights.
    (define run-network
      (function (weights)
        (define index -1)
        (define sums
          (fold-items
            (function (total input)
              (set index (+ index 1))
              (floats-add total (floats-multiply input (floats-select (get-block weights index) spread-positions))))
            0 spread-inputs))
        (define activities (floats-map '(tanh v) 'v sums))
        (define misses
          (combine-items
            (function (target output)
              (define own (get-output-weights weights output))
              (define neuron -1)
              (floats-subtract
                (fold-items
                  (function (total start)
                    (floats-add total (floats-multiply (floats-slice activities (* start example-count) (* (+ start 1) example-count))
                                                       (floats-slice own start (+ start 1)))))
                  (floats-slice own neurons width) (count-to neurons))
                target))
            wanted output-indices))
        (define error
          (sum-items (prepend (* decay (read-float-sum (floats-multiply weights weights)))
                              (map-items (function (miss) (read-float-sum (floats-multiply miss miss))) misses))))
        (list error activities misses)))

    ; (rows of J^T*J, J^T*miss), with the decay.
    (define build-normal-equations
      (function (weights activities misses)
        (define slopes (floats-subtract 1 (floats-multiply activities activities)))
        (define columns
          (floats-join (floats-join (map-items (function (input) (floats-multiply slopes input)) spread-inputs)) activities ones))
        (define multiply-by-columns
          (function (vector) (floats-sum-groups (floats-multiply (floats-select vector tile-positions) columns) example-count)))
        (define gram
          (map-items
            (function (index) (multiply-by-columns (floats-slice columns (* index example-count) (* (+ index 1) example-count))))
            (count-to column-count)))
        (define own-weights (map-items (function (output) (get-output-weights weights output)) output-indices))
        (define spread-weights (map-items (function (own) (repeat-floats (floats-slice own 0 neurons) blocks)) own-weights))
        ; How much two neurons push the same outputs: one row per neuron.
        (define shared-pushes
          (map-items
            (function (neuron)
              (fold-items floats-add 0
                (combine-items (function (own spread) (floats-multiply spread (floats-slice own neuron (+ neuron 1)))) own-weights spread-weights)))
            (count-to neurons)))
        (define neuron-rows '())
        (define index 0)
        (map-items
          (function (products)
            (if (< index hidden)
                (do
                  (define neuron (math:mod index neurons))
                  (define to-outputs (floats-slice products hidden column-count))
                  (set neuron-rows
                    (prepend
                      (floats-join
                        (floats-multiply (floats-slice products 0 hidden) (get-item-at shared-pushes neuron))
                        (floats-join (map-items (function (own) (floats-multiply to-outputs (floats-slice own neuron (+ neuron 1)))) own-weights)))
                      neuron-rows))))
            (set index (+ index 1)))
          gram)
        (define activity-products (drop-items hidden gram))
        (define output-rows
          (fold-items join-lists '()
            (combine-items
              (function (output spread)
                (map-items
                  (function (products)
                    (floats-join
                      (floats-multiply (floats-slice products 0 hidden) spread)
                      (floats-range 0 0 (* output width))
                      (floats-slice products hidden column-count)
                      (floats-range 0 0 (* (- (- (count-items outputs) output) 1) width))))
                  activity-products))
              output-indices spread-weights)))
        (define products (map-items multiply-by-columns misses))
        (define target
          (floats-join
            (fold-items floats-add 0
              (combine-items (function (product spread) (floats-multiply (floats-slice product 0 hidden) spread)) products spread-weights))
            (floats-join (map-items (function (product) (floats-slice product hidden column-count)) products))))
        (list (join-lists (reverse-items neuron-rows) output-rows) (floats-add target (floats-multiply decay weights)))))

    (define add-to-diagonal
      (function (rows amount)
        (define row-index -1)
        (map-items
          (function (row)
            (set row-index (+ row-index 1))
            (floats-add row (floats-multiply amount (floats-slice one-hot (- (- size 1) row-index) (- (- (* 2 size) 1) row-index)))))
          rows)))

    (define weights (floats-subtract (floats-multiply 2 (random-floats size network-training-seed)) 1))
    (define run (run-network weights))
    (define errors (list (first run)))
    (define damping 1)
    (define iteration 0)
    (define is-done false)
    (while (not is-done)
      (define equations (build-normal-equations weights (get-second run) (get-third run)))
      ; The longest step that shrinks the error: more damping makes it shorter.
      (define has-moved false)
      (while (not (or has-moved is-done))
        (define next (floats-subtract weights (solve-linear-system (add-to-diagonal (first equations) (+ decay damping)) (get-second equations))))
        (define next-run (run-network next))
        (if (< (first next-run) (first run))
            (do
              (set weights next)
              (set run next-run)
              (set has-moved true)
              (set damping (pick-larger (/ damping 4) network-smallest-damping)))
            (do
              (set damping (* damping 4))
              (if (> damping network-largest-damping) (set is-done true)))))
      (set errors (prepend (first run) errors))
      (set iteration (+ iteration 1))
      (if (or (>= iteration network-iterations)
              (and (> iteration network-stall-window) (> (first run) (* 99/100 (get-item-at errors network-stall-window)))))
          (set is-done true)))

    ; Back to the sizes that the inputs and outputs came with.
    (define index -1)
    (define input-weights
      (map-items
        (function (column) (set index (+ index 1)) (floats-divide (get-block weights index) (get-third column)))
        scaled-inputs))
    (define biases
      (fold-items (function (total pair) (floats-subtract total pair)) (get-block weights (count-items inputs))
        (combine-items (function (own column) (floats-multiply own (get-second column))) input-weights scaled-inputs)))
    (list
      (map-items
        (function (neuron)
          (floats-join (map-items (function (own) (floats-slice own neuron (+ neuron 1))) (join-lists input-weights (list biases)))))
        (count-to neurons))
      (combine-items
        (function (column output)
          (define own (floats-multiply (get-output-weights weights output) (get-third column)))
          (floats-join (floats-slice own 0 neurons) (floats-add (floats-slice own neurons width) (get-second column))))
        scaled-outputs output-indices))))

; ---- Functions ----

(document 'train_network "Neural networks" "train_network(formula, unknowns, ranges, neurons, examples)"
  "Trains a small neural network to imitate formula, from random examples of its values. The network has one layer of tanh neurons. It comes back as a formula of the unknowns, so derive, heatmap and inverse_kinematics work on it."
  '(("formula" "what to learn: a formula, a vector, or a 4x4 transform T1*T2*T3 for its position")
    ("unknowns" "the inputs, like [q1, q2]")
    ("ranges" "where the examples come from, one [start, end] per input")
    ("neurons" "how many, up to 32. More learn finer details")
    ("examples" "how many. Optional: 500"))
  "unknown x; net = train_network(sin(x), [x], [[-3, 3]], 4); plot(net, sin(x), -6, 6)")

(define math:train_network
  (function (arguments)
    (define name "train_network")
    (define size (count-items arguments))
    (if (or (< size 4) (> size 5)) (fail "write train_network(formula, unknowns, ranges, neurons), like train_network(sin(x), [x], [[-3, 3]], 4)"))
    (define formulas (read-network-outputs name (first arguments)))
    (define names (expect-unknowns name (get-second arguments)))
    (define ranges (read-network-ranges name (get-third arguments) (count-items names)))
    (define neurons (read-network-count name "a number of neurons" (get-item-at arguments 3) network-largest-neurons))
    (define count (if (= size 5) (read-network-count name "a number of examples" (get-item-at arguments 4) network-largest-examples)
                      network-default-examples))
    (define inputs (draw-network-inputs ranges count network-training-seed))
    (define question (list formulas names ranges neurons count))
    (define known (keep-items (function (entry) (= (first entry) question)) trained-networks))
    (define network
      (if (not (is-empty known)) (get-second (first known))
          (do
            (define fitted (fit-network inputs (evaluate-over-inputs formulas names inputs) neurons))
            (define activities (map-items (function (weights) (math:tanh (build-weighted-sum weights names))) (first fitted)))
            (define outputs (map-items (function (weights) (build-weighted-sum weights activities)) (get-second fitted)))
            (set trained-networks (take-items kept-networks (prepend (list question outputs) trained-networks)))
            outputs)))
    (if (or (is-matrix (first arguments)) (is-vector (first arguments))) (build-list network) (first network))))

(document 'network_error "Neural networks" "network_error(network, formula, unknowns, ranges)"
  "How far the network is from the formula it learned, on 1000 random inputs that it never saw: [mean distance, largest distance]."
  '(("network" "from train_network")
    ("formula" "what it learned")
    ("unknowns" "the inputs, like [q1, q2]")
    ("ranges" "where to test, one [start, end] per input. Wider than the training shows where it fails"))
  "unknown x; net = train_network(sin(x), [x], [[-3, 3]], 4); network_error(net, sin(x), [x], [[-3, 3]])")

(define math:network_error
  (function (network formula unknowns ranges)
    (define name "network_error")
    (define names (expect-unknowns name unknowns))
    (define guesses (read-network-outputs name network))
    (define truths (read-network-outputs name formula))
    (if (not (= (count-items guesses) (count-items truths)))
        (fail name "needs a network and a formula with as many outputs, got" (count-items guesses) "and" (count-items truths)))
    (define inputs (draw-network-inputs (read-network-ranges name ranges (count-items names)) network-test-count network-test-seed))
    (define squares
      (fold-items floats-add 0
        (combine-items
          (function (guess truth) (define miss (floats-subtract guess truth)) (floats-multiply miss miss))
          (evaluate-over-inputs guesses names inputs) (evaluate-over-inputs truths names inputs))))
    (define distances (floats-map '(^ v 1/2) '(v) squares))
    (define show (function (value) (floats-get-decimal (floats (list value)) 0 4)))
    (build-list (list (show (/ (floats-sum distances) network-test-count)) (show (floats-max distances))))))
