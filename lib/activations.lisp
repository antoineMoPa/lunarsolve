; Activation functions: relu leaky_relu sigmoid tanh softplus gelu silu (swish) elu erf step softmax.
;
; On exact numbers they return exact values when there is one: relu(-3) is 0, sigmoid(0) is 1/2.
; Otherwise the call stays as written: sigmoid(x). A list gets the function item by item.
; plot draws them with numbers on the way (vm/src/numeric.rs).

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

(define math:relu (function (x) (apply-activation 'relu (list x))))
(define math:leaky_relu (function (x a) (apply-activation 'leaky_relu (list x a))))
(define math:sigmoid (function (x) (apply-activation 'sigmoid (list x))))
(define math:tanh (function (x) (apply-activation 'tanh (list x))))
(define math:softplus (function (x) (apply-activation 'softplus (list x))))
(define math:gelu (function (x) (apply-activation 'gelu (list x))))
(define math:silu (function (x) (apply-activation 'silu (list x))))
(define math:swish math:silu)
(define math:elu (function (x a) (apply-activation 'elu (list x a))))
(define math:erf (function (x) (apply-activation 'erf (list x))))
; 0 below zero, 1 from zero up. It is the derivative of relu.
(define math:step (function (x) (apply-activation 'step (list x))))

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
