; Turns a math value into LaTeX: (* -1 (^ x -2)) -> "-\\frac{1}{x^{2}}"

(load "formatter.lisp")

(define wrap-latex
  (function (text) (join-texts "\\left(" text "\\right)")))

(define format-latex
  (function (value)
    (if (is-text value) (format-latex-text value)
    (if (is-pi value) "\\pi"
    (if (= value 'ⅈ) "i"
    (if (= value '∞) "\\infty"
    (if (= value '(exp 1)) "e"
    (if (is-symbol value) (format-latex-name value)
    (if (is-call-to '+ value) (format-latex-sum (rest value))
    (if (is-matrix value) (format-latex-matrix value)
    (if (is-call-to '[] value)
        (join-texts "\\left["
                    (join-with ",\\; " (map-items format-latex (rest value)))
                    "\\right]")
    (if (and (is-list value) (contains-item '(== != < <= > >=) (first value)))
        (join-texts (format-latex (get-second value))
                    (find-text-for (first value) latex-comparisons)
                    (format-latex (get-third value)))
    (if (and (is-number value) (or (is-integer value) (is-approximate value))) (format-value value)
    (if (or (is-number value)
            (is-call-to '* value)
            (and (is-call-to '^ value) (is-negative-number (get-third value))))
        (format-latex-fraction value)
    (if (is-call-to '^ value) (format-latex-power (get-second value) (get-third value))
    (if (is-shape value) (format-latex-shape value)
    (if (has-own-format value) ((get-third (find-own-format value)) value)
    (if (is-list value) (format-latex-call (first value) (rest value))
        (format-latex-text (format-value value))))))))))))))))))))

; A matrix is shown with round brackets: \begin{pmatrix} 1 & 2 \\ 3 & 4 \end{pmatrix}
(define format-latex-matrix
  (function (matrix)
    (join-texts "\\begin{pmatrix}"
                (join-with " \\\\ "
                  (map-items (function (row) (join-with " & " (map-items format-latex (rest row))))
                             (rest matrix)))
                "\\end{pmatrix}")))

(define latex-comparisons
  '((== " = ") (!= " \\neq ") (< " < ") (<= " \\le ") (> " > ") (>= " \\ge ")))

; The text of a name in ((name text)...), or nothing.
(define find-text-for
  (function (name pairs)
    (define found (keep-items (function (pair) (= (first pair) name)) pairs))
    (if (is-empty found) nothing (get-second (first found)))))

; ---- Names and texts ----

(define greek-names
  '(alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi pi rho sigma tau
    upsilon phi chi psi omega Gamma Delta Theta Lambda Xi Pi Sigma Upsilon Phi Psi Omega))

; x1 and x_1 -> x_{1}, alpha -> \alpha, speed -> \mathrm{speed}
(define format-latex-name
  (function (name)
    (define text (format-value name))
    (define end (skip-characters text 0 is-letter))
    (define base (slice-text text 0 end))
    (define start
      (if (= (peek-text text end (+ end 1)) "_") (+ end 1) end))
    (define index (slice-text text start (count-items text)))
    (if (or (= base "") (= index ""))
        (if (= base text) (format-latex-word text) (format-latex-text text))
        (join-texts (format-latex-word base)
                    "_{" (if (= (skip-characters index 0 is-digit) (count-items index))
                             index
                             (format-latex-text index)) "}"))))

(define format-latex-word
  (function (word)
    (if (= (count-items word) 1) word
    (if (contains-item greek-names (make-symbol word)) (join-texts "\\" word)
        (join-texts "\\mathrm{" word "}")))))

(define latex-escapes
  '(("\\" "\\textbackslash{}") ("{" "\\{") ("}" "\\}") ("$" "\\$") ("&" "\\&") ("#" "\\#")
    ("%" "\\%") ("_" "\\_") ("^" "\\textasciicircum{}") ("~" "\\textasciitilde{}")))

(define format-latex-text
  (function (text)
    (define position 0)
    (define result "")
    (while (< position (count-items text))
      (define character (get-character text position))
      (define escape (find-text-for character latex-escapes))
      (set result (join-texts result (if (= escape nothing) character escape)))
      (set position (+ position 1)))
    (join-texts "\\text{" result "}")))

; ---- Operations ----

(define format-latex-operand
  (function (minimum-precedence value)
    (if (< (get-precedence value) minimum-precedence)
        (wrap-latex (format-latex value))
        (format-latex value))))

(define format-latex-sum
  (function (terms)
    (fold-items
      (function (joined term)
        (define text (format-latex term))
        (if (= (get-character text 0) "-")
            (join-texts joined " - " (slice-text text 1 (count-items text)))
            (join-texts joined " + " text)))
      (format-latex (first terms))
      (rest terms))))

(define format-latex-fraction
  (function (value)
    (define parts (split-fraction value))
    (define above (format-latex-factors (get-second parts)))
    (join-texts
      (if (first parts) "-" "")
      (if (is-empty (get-third parts)) above
          (join-texts "\\frac{" above "}{" (format-latex-factors (get-third parts)) "}")))))

; A fraction bar already groups a single factor, so (x + 1)/2 needs no parentheses.
(define format-latex-factors
  (function (factors)
    (if (is-empty factors) "1"
    (if (is-empty (rest factors)) (format-latex (first factors))
        (fold-items
          (function (joined factor)
            (define text (format-latex-operand 3 factor))
            ; 2 3^x would read as 23^x.
            (join-texts joined (if (is-digit (get-character text 0)) " \\cdot " " \\, ") text))
          (format-latex-operand 3 (first factors))
          (rest factors))))))

(define format-latex-power
  (function (base exponent)
    (define root (if (is-number exponent) (get-denominator exponent) 1))
    (if (and (> root 1) (= (get-numerator exponent) 1))
        (join-texts "\\sqrt"
                    (if (= root 2) "" (join-texts "[" (format-value root) "]"))
                    "{" (format-latex base) "}")
    (if (or (is-call-to 'sin base) (is-call-to 'cos base))
        (join-texts "\\" (format-value (first base)) "^{" (format-latex exponent) "}"
                    (wrap-latex (format-latex (get-second base))))
        (join-texts (if (is-call-to 'exp base)
                        (wrap-latex (format-latex base))
                        (format-latex-operand 5 base))
                    "^{" (format-latex exponent) "}")))))

(define latex-functions
  '((sin "\\sin") (cos "\\cos") (ln "\\ln") (atan "\\arctan") (asin "\\arcsin") (gamma "\\Gamma")))

(define format-latex-call
  (function (name arguments)
    (if (= name 'exp) (join-texts "e^{" (format-latex (first arguments)) "}")
    (if (= name 'abs) (join-texts "\\left|" (format-latex (first arguments)) "\\right|")
        (do
          (define command (find-text-for name latex-functions))
          (join-texts
            (if (= command nothing) (format-latex-name name) command)
            (wrap-latex (join-with ", " (map-items format-latex arguments)))))))))
