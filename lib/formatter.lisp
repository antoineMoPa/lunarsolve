; Turns a math value into text: (* -1 (^ x -2)) -> "-1/x^2"

(load "simplify.lisp")

; Domains write their own values: (register-format 'set format-set format-latex-set).
(define own-formats '())

(define register-format
  (function (kind format format-as-latex)
    (set own-formats (prepend (list kind format format-as-latex) own-formats))))

(define find-own-format
  (function (value)
    (first (keep-items (function (entry) (= (first entry) (first value))) own-formats))))

(define has-own-format
  (function (value)
    (and (is-list value) (not (is-empty value))
         (has-item (function (entry) (= (first entry) (first value))) own-formats))))

(define is-negative-number
  (function (expression) (and (is-number expression) (< expression 0))))

; 1 for a sum or a leading minus, 2 for a product or a fraction, 4 for a power, 5 for the rest.
(define get-precedence
  (function (expression)
    (if (is-number expression)
        (if (< expression 0) 1 (if (or (is-integer expression) (is-approximate expression)) 5 2))
    (if (is-call-to '+ expression) 1
    (if (is-call-to '* expression) (if (is-negative-number (get-second expression)) 1 2)
    (if (is-call-to '^ expression)
        (if (= (get-third expression) 1/2) 5
        (if (is-negative-number (get-third expression)) 2 4))
        5))))))

(define format-math
  (function (expression)
    (if (is-call-to '+ expression) (format-sum (rest expression))
    (if (is-approximate expression) (format-value expression)
    (if (is-pi expression) "pi"
    (if (= expression 'ⅈ) "i"
    (if (= expression '∞) "infinity"
    (if (= expression '(exp 1)) "e"
    (if (is-call-to 'plot expression)
        (join-texts "plot of "
          (join-with ", " (map-items first (get-plot-items expression)))
          ". To see it, run: lunarsolve --web")
    (if (is-call-to '[] expression)
        (join-texts "[" (join-with ", " (map-items format-math (rest expression))) "]")
    (if (and (is-list expression) (contains-item '(== != < <= > >=) (first expression)))
        (join-texts (format-math (get-second expression))
                    " " (format-value (first expression)) " "
                    (format-math (get-third expression)))
    (if (or (not (or (is-number expression) (is-list expression)))
            (and (is-integer expression) (>= expression 0)))
        (format-value expression)
    (if (or (is-number expression)
            (is-call-to '* expression)
            (and (is-call-to '^ expression) (is-negative-number (get-third expression))))
        (format-fraction expression)
    (if (and (is-call-to '^ expression) (= (get-third expression) 1/2))
        (join-texts "sqrt(" (format-math (get-second expression)) ")")
    (if (is-call-to '^ expression)
        (join-texts (format-operand 5 (get-second expression))
                    "^"
                    (format-operand 4 (get-third expression)))
    (if (is-shape expression) (format-shape expression)
    (if (has-own-format expression) ((get-second (find-own-format expression)) expression)
        (join-texts (format-value (first expression))
                    "("
                    (join-with ", " (map-items format-math (rest expression)))
                    ")"))))))))))))))))))

; Adds parentheses around an expression that binds less tightly than its surroundings.
(define format-operand
  (function (minimum-precedence expression)
    (if (< (get-precedence expression) minimum-precedence)
        (join-texts "(" (format-math expression) ")")
        (format-math expression))))

; The items of (plot kind names ranges items)
(define get-plot-items
  (function (plot) (get-third (rest (rest plot)))))

(define join-with
  (function (separator texts)
    (if (is-empty texts) ""
        (fold-items
          (function (joined text) (join-texts joined separator text))
          (first texts)
          (rest texts)))))

(define format-sum
  (function (terms)
    (fold-items
      (function (joined term)
        (define text (format-math term))
        (if (= (get-character text 0) "-")
            (join-texts joined " - " (slice-text text 1 (count-items text)))
            (join-texts joined " + " text)))
      (format-math (first terms))
      (rest terms))))

; Returns (is-negative numbers-and-factors-above numbers-and-factors-below), with negative powers
; below the fraction bar.
(define split-fraction
  (function (expression)
    (define pair (split-term expression))
    (define coefficient (get-second pair))
    (define factors
      (if (is-call-to '* (first pair)) (rest (first pair)) (list (first pair))))
    (define is-below
      (function (factor) (is-negative-number (get-second (split-power factor)))))
    (define above
      (merge-number-roots (keep-items (function (factor) (not (is-below factor))) factors)))
    (define below
      (map-items
        (function (factor) (build-power (get-second factor) (- (get-third factor))))
        (keep-items is-below factors)))
    (define size (if (< coefficient 0) (- coefficient) coefficient))
    ; An approximate number is one decimal factor, not a fraction.
    (define top-number (if (is-approximate size) size (get-numerator size)))
    (list (< coefficient 0)
          (list-factors top-number above)
          (list-factors (if (is-approximate size) 1 (get-denominator coefficient)) below))))

(define format-fraction
  (function (expression)
    (define parts (split-fraction expression))
    (define below (get-third parts))
    (join-texts
      (if (first parts) "-" "")
      (format-factors (get-second parts))
      (if (is-empty below) ""
      (if (> (count-items below) 1)
          (join-texts "/(" (format-factors below) ")")
          (join-texts "/" (format-factors below)))))))

; 2^(1/2) * 3^(1/2) -> 6^(1/2)
(define merge-number-roots
  (function (factors)
    (define is-root
      (function (factor)
        (and (is-call-to '^ factor)
             (is-number (get-second factor)) (is-number (get-third factor)))))
    (define roots
      (map-items (function (root) (list (get-third root) (get-second root)))
        (keep-items is-root factors)))
    (join-lists
      (map-items (function (pair) (list '^ (get-second pair) (first pair)))
        (merge-pairs * roots))
      (keep-items (function (factor) (not (is-root factor))) factors))))

; Leaves out every 1.
(define list-factors
  (function (number factors)
    (keep-items (function (factor) (not (= factor 1))) (prepend number factors))))

(define format-factors
  (function (factors)
    (if (is-empty factors)
        "1"
        (join-with "*" (map-items (function (factor) (format-operand 3 factor)) factors)))))
