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

(define math:relu (function (x) (apply-activation 'relu (list x))))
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
