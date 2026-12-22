; What math programs use while they run: operators, comparisons, lists, rules and functions.
;
; A math value is a number, true, false, a text, nothing, a function, a formula in the standard
; form of simplify.lisp, a list ([] item...), an undecided comparison (== left right), or a plot
; as plots.lisp describes it.

(load "formatter.lisp")
(load "matrices.lisp")

; ---- Checks ----

(define comparison-names '(== != < <= > >=))

(define is-comparison
  (function (value)
    (and (is-list value) (contains-item comparison-names (first value)))))

; logic.lisp and sets.lisp build these.
(define logic-names '(and or not implies iff in))

(define is-logic-call
  (function (value) (and (is-list value) (not (is-empty value)) (contains-item logic-names (first value)))))

(define is-logic
  (function (value)
    (or (= value true) (= value false) (is-unknown value) (is-comparison value) (is-logic-call value))))

(define is-set
  (function (value) (or (is-call-to 'set value) (is-call-to 'intervals value))))

(define is-formula
  (function (value)
    (or (is-number value) (is-symbol value)
        (and (is-list value)
             (not (is-call-to '[] value)) (not (is-call-to 'plot value))
             (not (is-media value))
             (not (is-logic-call value))
             (not (is-comparison value))))))

; show_image and play_sound build (image matrix) and (sound rate vector). Other domains (life,
; bitplot, quantum) build (picture data): see app/src/json.rs.
(define is-media
  (function (value) (or (is-call-to 'image value) (is-call-to 'sound value)
        (is-drawn-data value)
        (is-call-to 'picture value))))

; Domains keep some values as plain data and draw them only when shown, like (schematic ...) of
; circuits.lisp. (register-picture-maker 'schematic make) adds one: make turns the data into a
; (picture ...) when a program shows it.
(define picture-makers '())
(define picture-maker-kinds '())

(define register-picture-maker
  (function (kind make)
    (set picture-makers (prepend (list kind make) picture-makers))
    (set picture-maker-kinds (prepend kind picture-maker-kinds))))

(define is-drawn-data
  (function (value)
    (and (is-list value) (not (is-empty value)) (contains-item picture-maker-kinds (first value)))))

(define convert-data-to-picture
  (function (value)
    (if (not (is-drawn-data value)) value
        (do
          (define found (keep-items (function (entry) (= (first entry) (first value))) picture-makers))
          ((get-second (first found)) value)))))

; What the terminal shows. A shape with unknowns has no picture, and gives (formula text latex).
(define describe-media-text
  (function (value)
    (define shown (convert-data-to-picture value))
    (if (is-call-to 'formula shown) (get-second shown) (signal-describe-media shown))))

(define expect-formula
  (function (value)
    (if (not (is-formula value)) (fail "cannot calculate with" (format-math value)))
    value))

(define expect-math-list
  (function (value)
    ; A finite set works wherever a list does.
    (if (is-call-to 'set value) (return (prepend '[] (rest value))))
    (if (not (is-call-to '[] value)) (fail "expected a list, got" (format-math value)))
    value))

(define check-condition
  (function (value)
    (if (or (= value true) (= value false)) value
    (if (or (is-comparison value) (is-logic-call value)) (fail "cannot decide if" (format-math value))
        (fail "expected true or false, got" (format-math value))))))

(define check-loop-bound
  (function (value)
    (if (not (is-number value))
        (fail "a range needs numbers, got" (format-math value)))
    value))

; ---- Operators ----

(define are-numbers
  (function (left right) (and (is-number left) (is-number right))))

(define add
  (function (left right)
    (if (are-numbers left right) (+ left right)
    (if (or (is-math-list left) (is-math-list right)) (add-lists left right)
        (add-formulas (expect-formula left) (expect-formula right))))))

(define multiply
  (function (left right)
    (if (are-numbers left right) (* left right)
    (if (or (is-math-list left) (is-math-list right)) (multiply-lists left right)
        (build-product (list (expect-formula left) (expect-formula right)))))))

(define subtract
  (function (left right)
    (if (are-numbers left right) (- left right) (add left (multiply -1 right)))))

(define divide
  (function (left right) (multiply left (raise right -1))))

;; a // b is the whole part of a/b, rounded down: 7 // 2 is 3 and -7 // 2 is -4.
(define divide-whole
  (function (left right)
    (do (check-integers "//" (list left right)) (discrete-math 'quotient left right))))

(define raise
  (function (base exponent)
    (if (is-math-list base) (raise-matrix base exponent)
        (build-power (expect-formula base) (expect-formula exponent)))))

; ---- Comparisons ----
; Each returns true, false, or the comparison itself when it depends on an unknown.

(define equate
  (function (left right)
    (if (= left right) true
    (if (and (is-formula left) (is-formula right) (or (contains-infinity left) (contains-infinity right))
             (is-empty (list-variables (list '+ left right)))) false
    (if (and (is-formula left) (is-formula right))
        (do (define difference (subtract left right))
            ; (sqrt(2)/2 + sqrt(2)/2*i)^2 == i only shows once multiplied out.
            (if (not (is-number difference)) (set difference (math:simplify (math:expand difference))))
            (if (is-number difference) (= difference 0) (list '== left right)))
    (if (and (is-call-to '[] left) (is-call-to '[] right))
        (equate-lists left right)
    (if (and (is-set left) (is-set right)) (are-equal-sets left right)
    (if (and (is-logic left) (is-logic right)) (compare-logic left right)
        false))))))))

(define equate-lists
  (function (left right)
    (if (not (= (count-items left) (count-items right))) false
        (do
          (define left-items (rest left))
          (define right-items (rest right))
          (define result true)
          (while (not (is-empty left-items))
            (define same (equate (first left-items) (first right-items)))
            (if (= same false) (return false))
            (if (not (= same true)) (set result (list '== left right)))
            (set left-items (rest left-items))
            (set right-items (rest right-items)))
          result))))

(define differ
  (function (left right)
    (define same (equate left right))
    (if (is-comparison same) (list '!= left right) (build-not same))))

(define compare-order
  (function (name compare-numbers left right)
    (define difference (subtract left right))
    (if (is-number difference) (return (compare-numbers difference 0)))
    ; sqrt(2) < 3/2: without unknowns, decimals decide, unless both sides are too close.
    (define size (if (contains-infinity difference) (measure-infinity left right) (approximate-formula difference 15)))
    (if (and (is-number size) (> (get-size size) 1/1000000000000)) (compare-numbers size 0) (list name left right))))

; Infinity is above every number. Returns 1, -1, or nothing when an unknown or both sides decide.
(define measure-infinity
  (function (left right)
    (define get-sign (function (value) (if (= value '∞) 1 (if (= value '(* -1 ∞)) -1 0))))
    (define sign (- (get-sign left) (get-sign right)))
    (if (or (= sign 0) (not (is-empty (list-variables (list '+ left right))))) nothing sign)))

(define contains-infinity
  (function (formula)
    (if (is-list formula) (has-item contains-infinity (rest formula)) (= formula '∞))))

(define is-below (function (left right) (compare-order '< < left right)))
(define is-at-most (function (left right) (compare-order '<= <= left right)))
(define is-above (function (left right) (compare-order '> > left right)))
(define is-at-least (function (left right) (compare-order '>= >= left right)))

; ---- Lists ----

(define get-list-items (function (value) (rest (expect-math-list value))))

; Positions start at 1. A list of positions, like the range of v[1..2], gives a list.
(define get-list-item
  (function (value position)
    (define items (get-list-items value))
    (if (is-math-list position)
        (return (build-list (map-items (function (each) (get-list-item value each)) (rest position)))))
    (if (not (and (is-integer position) (>= position 1) (<= position (count-items items))))
        (fail "the list has no item" (format-math position)))
    (while (> position 1)
      (set items (rest items))
      (set position (- position 1)))
    (first items)))

; ---- Patterns and rules ----

; What follows the first operand: (+ a b) -> b, and (+ a b c) -> (+ b c)
(define get-other-operands
  (function (formula)
    (if (= (count-items formula) 3)
        (get-third formula)
        (prepend (first formula) (rest (rest formula))))))

(define fail-match
  (function (value) (fail "no case of match fits" (format-math value))))

; Each entry is (name argument-count rules), and the oldest rule comes first.
(define rule-table '())

(define find-rule-entries
  (function (name)
    (keep-items (function (entry) (= (first entry) name)) rule-table)))

(define has-rules
  (function (name) (not (is-empty (find-rule-entries name)))))

(define add-rule
  (function (name argument-count rule)
    (define entries (find-rule-entries name))
    (define rules (if (is-empty entries) '() (get-third (first entries))))
    (if (not (is-empty entries))
        (if (not (= (get-second (first entries)) argument-count))
            (fail "every rule of" name "must have" (get-second (first entries)) "argument(s)")))
    (set rule-table
      (prepend (list name argument-count (join-lists rules (list rule)))
        (keep-items (function (entry) (not (= (first entry) name))) rule-table)))))

; The first rule that fits wins.
(define apply-rules
  (function (name arguments)
    (define rules (get-third (first (find-rule-entries name))))
    (while (not (is-empty rules))
      (define result ((first rules) arguments))
      (if (not (is-empty result)) (return (first result)))
      (set rules (rest rules)))
    (fail "no rule fits" (format-math (prepend name arguments)))))

; ---- Functions ----

(define build-symbolic-call
  (function (name arguments) (prepend name (map-items expect-formula arguments))))

(define contains-variable
  (function (formula variable)
    (if (is-list formula)
        (has-item (function (argument) (contains-variable argument variable)) (rest formula))
        (= formula variable))))

(define list-variables
  (function (formula)
    (if (is-unknown formula) (list formula)
    (if (is-list formula)
        (fold-items
          (function (found argument)
            (join-lists found
              (keep-items
                (function (variable) (not (contains-item found variable)))
                (list-variables argument))))
          '()
          (rest formula))
        '()))))

(define call-with-only-variable
  (function (callee formula)
    (define variables (list-variables formula))
    (if (> (count-items variables) 1)
        (fail "name the variable, like derive(a*x, x)"))
    ; The derivative of a constant is 0 for any variable.
    (callee formula (if (is-empty variables) 'x (first variables)))))

(define call-known-function
  (function (name argument) (build-function-call name (list (expect-formula argument)))))

(document 'e "Constants" "e" "2.71828..., the base of ln."
  '()
  "ln(e)")

; Programs can define these names again, like any variable.
(define math:e '(exp 1))
(document 'pi "Constants" "pi" "3.14159..., exact in formulas. π is the same."
  '()
  "approx(pi, 20)")

(define math:pi 'π)
(document 'π "Constants" "π" "The same as pi."
  '()
  "cos(π)")

(define math:π 'π)

(document 'sin "Functions" "sin(x)" "The sine, in radians."
  '(("x" "an angle in radians"))
  "sin(pi/6)")

(define math:sin (function (x) (call-known-function 'sin x)))
(document 'cos "Functions" "cos(x)" "The cosine, in radians."
  '(("x" "an angle in radians"))
  "cos(pi/3)")

(define math:cos (function (x) (call-known-function 'cos x)))
(document 'exp "Functions" "exp(x)" "e to the power x."
  '(("x" "a number or a formula"))
  "exp(i*pi)")

(define math:exp (function (x) (call-known-function 'exp x)))
(document 'ln "Functions" "ln(x)" "The natural logarithm."
  '(("x" "a number or a formula"))
  "ln(e^2)")

(define math:ln (function (x) (call-known-function 'ln x)))
(document 'sqrt "Functions" "sqrt(x)" "The square root, exact when it can be: sqrt(8) is 2*sqrt(2)."
  '(("x" "a number or a formula. Negative numbers give imaginary roots"))
  "sqrt(8)")

(define math:sqrt (function (x) (call-known-function 'sqrt x)))

(document 'floor "Functions" "floor(x)" "The largest integer at most x."
  '(("x" "a number"))
  "floor(7/2)")

(define math:floor
  (function (x)
    (if (not (is-number x)) (fail "floor expects a number, got" (format-math x)))
    (floor x)))

(document 'approx "Functions" "approx(value, digits)" "Shows value as a decimal. Also item by item on lists."
  '(("value" "a number, a formula or a list")
   ("digits" "significant digits, 1 to 100. Optional: 10"))
  "approx(pi, 30)")

; approx(value, digits): the numeric parts become decimals. Default is 10 digits.
(define math:approx
  (function (value digits)
    (if (not (and (is-number digits) (is-integer digits) (>= digits 1) (<= digits 100)))
        (fail "approx expects a number of digits from 1 to 100, got" (format-math digits)))
    (approximate-formula value digits)))

(document 'is_number "Functions" "is_number(value)" "True for a number, false for a formula."
  '(("value" "anything"))
  "is_number(2/3)")

(define math:is_number (function (value) (is-number value)))
(document 'is_unknown "Functions" "is_unknown(value)" "True for an unknown, declared with `unknown`."
  '(("value" "anything"))
  "unknown x; is_unknown(x)")

(define math:is_unknown (function (value) (is-unknown value)))

(document 'is_same "Rules" "is_same(left, right)" "True when both are written the same way. left == right also compares what they are worth."
  '(("left, right" "any values"))
  "unknown x; is_same(x + 1, 1 + x)")

(define math:is_same (function (left right) (= left right)))

(document 'is_free "Calculus" "is_free(formula, unknown)" "True when formula does not contain unknown."
  '(("formula" "any formula")
   ("unknown" "the unknown to look for"))
  "unknown x, y; is_free(y^2, x)")

(define math:is_free (function (formula x) (not (contains-variable formula x))))

(document 'length "Lists" "length(list)" "How many items the list has."
  '(("list" "a list"))
  "length([1, 2, 3])")

(define math:length (function (items) (count-items (get-list-items items))))
(document 'is_list "Lists" "is_list(value)" "True for a list, a vector or a matrix."
  '(("value" "anything"))
  "is_list([1, 2])")

(define math:is_list (function (value) (is-math-list value)))

(document 'append "Lists" "append(list, item)" "A new list with item at the end."
  '(("list" "a list")
   ("item" "the value to add"))
  "append([1, 2], 3)")

(define math:append
  (function (items item) (join-lists (expect-math-list items) (list item))))

(document 'join "Lists" "join(list)" "Joins the items into one text."
  '(("list" "a list of texts, numbers or formulas"))
  "join([\"x = \", 3])")

; Joins the items of a list into one text.
(define math:join
  (function (items)
    (fold-items
      (function (joined item) (join-texts joined (format-math item)))
      ""
      (get-list-items items))))

(document 'abs "Functions" "abs(x)" "The absolute value. The modulus of a complex number."
  '(("x" "a number or a formula"))
  "abs(3 + 4i)")

(define math:abs (function (x) (call-known-function 'abs x)))
(document 'atan "Functions" "atan(x)" "The arctangent, in radians."
  '(("x" "a number or a formula"))
  "atan(1)")

(define math:atan (function (x) (call-known-function 'atan x)))
(document 'is_integer "Functions" "is_integer(value)" "True for a whole number."
  '(("value" "anything"))
  "is_integer(6/3)")

(define math:is_integer (function (value) (is-integer value)))

; ---- Taking formulas apart ----

(define build-list (function (items) (prepend '[] items)))

(document 'variables "Calculus" "variables(formula)" "The unknowns of formula, as a list."
  '(("formula" "any formula"))
  "unknown x, y; variables(x*y + x)")

(define math:variables
  (function (value) (build-list (list-variables value))))

(document 'list_factors "Rules" "list_factors(formula)" "The factors of a product, as a list. Another formula is its only factor."
  '(("formula" "any formula"))
  "unknown x, y; list_factors(2*x*y)")
; 2*x*y -> [2, x, y]
(define math:list_factors
  (function (formula)
    (build-list (if (is-call-to '* formula) (rest formula) (list formula)))))

(document 'list_parts "Rules" "list_parts(formula)" "Every formula inside this one, itself included."
  '(("formula" "any formula"))
  "unknown x; list_parts(sin(x) + 1)")
(define math:list_parts
  (function (formula)
    (define collect-parts
      (function (found part)
        (if (contains-item found part) found
            (fold-items collect-parts
              (prepend part found)
              (if (is-list part) (rest part) '())))))
    (build-list (reverse-items (collect-parts '() formula)))))

(document 'count_parts "Rules" "count_parts(formula)" "How long a formula is: how many parts it has."
  '(("formula" "any formula"))
  "unknown x; count_parts(sin(x) + 1)")
; Measures how long a formula is.
(define math:count_parts
  (function (formula)
    (if (is-list formula)
        (fold-items
          (function (total part) (+ total (math:count_parts part)))
          1
          (rest formula))
        1)))

(document 'contains_call "Rules" "contains_call(formula, name)" "True when formula calls the function name somewhere."
  '(("formula" "any formula")
    ("name" "a function name, as a text like \"sin\""))
  "unknown x; contains_call(1 + sin(x), \"sin\")")
(define math:contains_call
  (function (formula name)
    (if (is-list formula)
        (or (= (format-value (first formula)) name)
            (has-item (function (part) (math:contains_call part name)) (rest formula)))
        false)))

; Applies the operation of a formula to new operands.
(define rebuild-formula
  (function (operation operands)
    (if (= operation '+) (build-sum operands)
    (if (= operation '*) (build-product operands)
    (if (= operation '^) (build-power (first operands) (get-second operands))
    (if (contains-item '(sin cos exp ln abs atan asin gamma) operation)
        (build-function-call operation operands)
    (if (contains-item activation-names operation)
        (build-activation-call operation operands)
    (if (contains-item logic-names operation) (build-logic operation operands)
    (if (contains-item comparison-names operation)
        ((get-second (first (keep-items (function (pair) (= (first pair) operation)) comparison-builders)))
         (first operands) (get-second operands))
        (prepend operation operands))))))))))

(define comparison-builders
  (list (list '== equate) (list '!= differ) (list '< is-below) (list '<= is-at-most)
        (list '> is-above) (list '>= is-at-least)))

(document 'replace "Calculus" "replace(formula, part, replacement)" "Puts replacement wherever part appears in formula."
  '(("formula" "where to look")
   ("part" "what to replace, like an unknown")
   ("replacement" "what to put instead"))
  "unknown x, y; replace(x^2 + x, x, y + 1)")

(define math:replace
  (function (formula part replacement)
    (if (= formula part) replacement
    (if (is-list formula)
        (rebuild-formula (first formula)
          (map-items
            (function (operand) (math:replace operand part replacement))
            (rest formula)))
        formula))))

(document 'make_hidden_unknown "Internal" "make_hidden_unknown(number)" "An unknown that no program can write, for the rules of the library."
  '(("number" "makes each hidden unknown different"))
  "")
(define math:make_hidden_unknown
  (function (number) (make-symbol (join-texts "hidden-" (format-value number)))))

(define maximum-degree 50)

(document 'coefficients "Calculus" "coefficients(formula, unknown)" "The coefficients of a polynomial, from the highest power down."
  '(("formula" "a polynomial in unknown")
   ("unknown" "the variable of the polynomial"))
  "unknown x; coefficients(3x^2 + 2x + 1, x)")

; 2*x^2 + 1 -> [2, 0, 1], and 0 -> []. Returns nothing if the formula is not a polynomial
; of x with plain numbers.
(define math:coefficients
  (function (formula x)
    (define pairs (map-items split-term (list-terms formula)))
    (define get-power
      (function (factors)
        (if (= factors 1) 0
        (if (= factors x) 1
        (if (and (is-call-to '^ factors) (= (get-second factors) x)
                 (is-integer (get-third factors))
                 (> (get-third factors) 0) (<= (get-third factors) maximum-degree))
            (get-third factors)
            -1)))))
    (if (has-item (function (pair) (= (get-power (first pair)) -1)) pairs)
        (return nothing))
    ; Terms are sorted from the highest power to the lowest.
    (define items '())
    (while (not (is-empty pairs))
      (define power (get-power (first (first pairs))))
      (define next-power (if (is-empty (rest pairs)) -1 (get-power (first (get-second pairs)))))
      (set items (prepend (get-second (first pairs)) items))
      (while (> power (+ next-power 1))
        (set items (prepend 0 items))
        (set power (- power 1)))
      (set pairs (rest pairs)))
    (build-list (reverse-items items))))

; ---- Simplifying and showing values ----

(document 'simplify_operands "Internal" "simplify_operands(formula)" "Simplifies each operand of formula, for simplify."
  '(("formula" "any formula"))
  "")
(define math:simplify_operands
  (function (formula)
    (if (is-list formula)
        (rebuild-formula (first formula) (map-items math:simplify_formula (rest formula)))
        formula)))

(document 'simplify "Calculus" "simplify(formula)" "Simplifies harder: cancels fractions, combines terms. Also item by item on lists."
  '(("formula" "a formula, a comparison or a list"))
  "unknown x; simplify((x^2 - 1)/(x - 1))")

; Works on any value: the items of a list, or both sides of an equation.
(define math:simplify
  (function (value)
    (if (or (is-call-to '[] value) (is-comparison value))
        (prepend (first value) (map-items math:simplify (rest value)))
    (if (is-formula value) (math:simplify_formula value)
    (if (is-logic-call value) (simplify-logic value)
        value)))))

; What a cell shows. A logic formula stays as the program wrote it.
(define simplify-shown
  (function (value) (if (is-logic-call value) value (math:simplify value))))

(define show-value
  (function (value) (format-math (simplify-shown value))))

; The web page needs what a program shows as values, the newest first. Elsewhere it is printed.
(define collects-outputs false)
(define cell-outputs '())

(define show-output
  (function (value)
    (if collects-outputs
        (set cell-outputs (prepend (describe-output (simplify-shown value)) cell-outputs))
        (if (is-media value)
            (print (describe-media-text value))
            (print (show-value value))))))

(define describe-output
  (function (value)
    (if (is-call-to 'plot value) value
    (if (is-media value) (convert-data-to-picture value)
    (if (is-text value) (list 'text value)
        (list 'formula (format-math value) (format-latex value)))))))

(document 'save "Language" "save(path)" "Writes this session to a file, in the terminal prompt."
  '(("path" "the file, like \"play.math\""))
  "")

; The terminal prompt handles save itself, so a call only arrives here from elsewhere.
(define math:save
  (function (path) (fail "save works in the terminal prompt. Here, use the Save button")))

(document 'print "Language" "print(value)" "Shows value, also from inside a function."
  '(("value" "anything"))
  "print(1/3)")

(define math:print (function (value) (show-output value)))
(document 'error "Language" "error(message)" "Stops the program with a message."
  '(("message" "a text"))
  "")

(define math:error (function (message) (fail (format-math message))))

(document 'help "Language" "help name" "Shows how to use a function. help alone lists them."
  '(("name" "a function or a symbol, like derive"))
  "help derive")

(define math:help "Try these, one line at a time:
  1/3 + 1/6                   exact numbers
  unknown x, y                names to calculate with
  x + x + 3
  derive(x^3)                 derivative. With several unknowns: derive(x*y, x)
  integrate(1/x)              integral, without the + C
  expand((x + 1)^3)
  plot(sin(x), cos(x))        graph, in lunarsolve --web. A range: plot(sin(x), -5, 5)
  plot(x^2 + y^2 + z^2 == 4)  surface of an equation
  heatmap(x*y)                colors for the values. With 3 unknowns, a cloud, a surface or cuts
  plot_complex(z^2 - 1)       colors of a complex formula. fractal(z^2 + c): Mandelbrot set
  f(n) = n^2 + 1              your own function
  f(5)
  function sum_to(n)          a longer one
    total = 0
    for k in 1..n
      total = total + k
    end
    return total
  end
  approx(sqrt(2))             1.414213562. approx(pi, 30): 30 digits. Also on lists
  fft([1, 2, 3, 4])           FFT, filters: also load_image, show_image, play_sound
  save(\"play.math\")           write this session to a file. Run it: lunarsolve play.math
  clear                       forget variables, functions, unknowns and rules
  help derive                 parameters of a function, with an example

Algebra: solve(x^2 == 4), solve(y == x^3 + 2, x), solve([x + y == 3, x - y == 1], [x, y])
Functions: derive integrate expand simplify plot sin cos exp ln sqrt abs atan floor
Integers: gcd lcm mod quotient is_prime next_prime primes factor divisors factorial binomial
  fibonacci totient power_mod inverse_mod bezout xor bitand bitor, and a // b rounds down
Activations: relu leaky_relu sigmoid tanh softplus gelu silu elu erf step softmax
Lists: sum product cumsum cumprod differences mean median min max sort reverse linspace range length append
Matrices: [[1, 2], [3, 4]] with + - * ^, dot cross norm transpose identity zeros size trace det
  inverse pinv rank rref solve matmul
Vectors: v.x v.xy v[1..2], u*v (dot), u .* v (also ./ .^), vec2 vec3 vec4 normalize, and 4x4 transforms: transform_matrix
  translation scaling rotation rotation_x rotation_y rotation_z transform_point
Robotics: dh inverse_kinematics ik_steps arm
Neural networks: train_network network_error
Data: load_table column fit_distribution log_likelihood regression find_minimum random_totals tail_mean
  growth_factors complete_rows projection_errors
Distributions: normal lognormal uniform exponential gamma_distribution weibull pareto poisson
  negative_binomial binomial_distribution, for density cumulative quantile random_sample
Constants: e pi i (the imaginary unit: (1 + 2i)*(3 - i), sqrt(-4), re im conj arg abs)
Powers: x^2 or x**2     Products: 2*x or 2x     Comments: # like this
Keys: Shift+Enter new line, Up and Down history, Ctrl-R search it, Ctrl-Y paste, Alt-Y older paste, Ctrl-D quit")

(set protected-names
  '(sin cos exp ln sqrt abs atan floor is_number is_integer is_unknown is_same is_free length
    append join print error help simplify replace variables coefficients list_factors list_parts
    count_parts contains_call simplify_operands make_hidden_unknown plot save π approx
    gcd pgcd lcm ppcm mod quotient is_prime next_prime primes factor divisors factorial
    binomial fibonacci totient power_mod inverse_mod bezout xor bitand bitor
    automaton life bitplot
    dot cross norm transpose identity zeros size trace det inverse pinv rank rref solve matmul
    dh inverse_kinematics ik_steps arm train_network network_error
    fft ifft fft2 ifft2 convolve convolve2d filter moving_average blur_kernel sobel_x sobel_y
    load_image load_image_rgb load_sound show_image play_sound
    re im conj arg rationalize_imaginary plot_complex fractal))
