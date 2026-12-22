; Turns the parser's trees into lisp code, which the VM compiles.
;
; The math name x becomes the lisp name math:x, so programs cannot break the library's lisp code.

(load "parser.lisp")

(define name-variable
  (function (name) (make-symbol (join-texts "math:" (format-value name)))))

; ---- What the translator knows about its surroundings ----

(define is-in-function false)
(define current-parameters '())

; Programs cannot redefine these. The math files of the library add the names they define.
(define protected-names '())
(define is-loading-library false)

(define check-definition
  (function (name)
    (if (not is-in-function)
        (if is-loading-library
            (set protected-names (prepend name protected-names))
            (if (contains-item protected-names name)
                (fail name "is built in, choose another name"))))))

(define translate-body
  (function (parameters body)
    (define outer-is-in-function is-in-function)
    (define outer-parameters current-parameters)
    (set is-in-function true)
    (set current-parameters parameters)
    (define code (translate body))
    (set is-in-function outer-is-in-function)
    (set current-parameters outer-parameters)
    code))

(define translate-program
  (function (tree)
    ; An earlier program may have failed inside a function.
    (set is-in-function false)
    (set current-parameters '())
    (translate tree)))

; ---- Trees ----

; The lisp functions of library.lisp that calculate with numbers and unknowns.
(define operator-functions
  '((+ add) (- subtract) (* multiply) (/ divide) (// divide-whole) (^ raise)
    (.* multiply-pointwise) (./ divide-pointwise) (.^ raise-pointwise)
    (== equate) (!= differ) (< is-below) (<= is-at-most) (> is-above) (>= is-at-least)
    (index get-list-item) (range build-range) (in is-member) (implies build-implication) (iff build-equivalence)))

(define find-operator-function
  (function (operator)
    (define found
      (keep-items (function (pair) (= (first pair) operator)) operator-functions))
    (if (is-empty found) (fail "unknown syntax" operator))
    (get-second (first found))))

(define translate
  (function (tree)
    ; clear works without parentheses, like a command.
    (if (= tree 'clear) (list (name-variable 'clear))
    (if (is-symbol tree) (name-variable tree)
    (if (not (is-list tree)) tree
    (if (= (first tree) 'help) (list 'describe-symbol (list 'quote (get-second tree)))
    (if (= (first tree) 'documented) (translate-documented (get-second tree) (get-third tree))
        (translate-tree (first tree) (rest tree)))))))))

; Registers the ## lines (docs.lisp), then defines. Other statements ignore their ## lines.
(define translate-documented
  (function (lines statement)
    (define code (translate statement))
    (define kind (if (is-list statement) (first statement) nothing))
    (define target
      (if (= kind 'function) (list (get-second statement) (get-third statement))
      (if (= kind 'rule) (list (get-second (get-second statement)) false)
      (if (= kind 'assign) (list (get-second statement) false)
          nothing))))
    (if (= target nothing) code
        (list 'do
          (list 'document-from-comments (list 'quote (first target))
                (list 'quote (get-second target)) (list 'quote lines))
          code))))

(define translate-tree
  (function (kind parts)
    (if (= kind 'local)
        (return (list (list 'function '() (translate-body '() (first parts))))))
    (if (= kind 'block)
        (if (is-empty parts) nothing (prepend 'do (map-items translate parts)))
    (if (= kind 'call) (translate-call (first parts) (rest parts))
    (if (= kind 'items) (prepend 'list (prepend ''[] (map-items translate parts)))
    (if (= kind 'component) (list 'get-vector-components (translate (first parts)) (get-second parts))
    (if (= kind 'set-items) (list 'build-set (prepend 'list (map-items translate parts)))
    (if (= kind 'collect) (translate-collection parts)
    (if (or (= kind 'and) (= kind 'or)) (translate-and-or kind (first parts) (get-second parts))
    (if (= kind 'not) (list 'build-not (translate (first parts)))
    (if (= kind 'unknown) (prepend 'do (map-items translate-declaration parts))
    (if (= kind 'assign)
        (do (check-definition (first parts))
            (list 'define (name-variable (first parts)) (translate (get-second parts))))
    (if (= kind 'function) (translate-function (first parts) (get-second parts) (get-third parts))
    (if (= kind 'return) (list 'return (translate (first parts)))
    (if (= kind 'if)
        (list 'if (translate-condition (first parts))
              (translate (get-second parts))
              (translate (get-third parts)))
    (if (= kind 'while)
        (list 'while (translate-condition (first parts)) (translate (get-second parts)))
    (if (= kind 'for) (translate-for (first parts) (get-second parts) (get-third parts))
    (if (= kind 'match) (translate-match (first parts) (rest parts))
    (if (= kind 'rule) (translate-rule (rest (first parts)) (get-second parts) (get-third parts))
    (if (and (= kind '-) (= (count-items parts) 1))
        (list 'subtract 0 (translate (first parts)))
        (prepend (find-operator-function kind) (map-items translate parts))))))))))))))))))))))

; b runs only when a does not decide: the code keeps a in a hidden variable.
(define translate-and-or
  (function (kind left right)
    (set loop-count (+ loop-count 1))
    (define name (make-symbol (join-texts "logic-" (format-value loop-count))))
    (define deciding (= kind 'or))
    (list 'do
      (list 'define name (translate left))
      (list 'if (list '= name deciding) deciding
        (list (if deciding 'build-or 'build-and) name (translate right))))))

; [value for name in source if condition] keeps name to itself, unlike a for loop.
(define translate-collection
  (function (parts)
    (define value (first parts))
    (define name (get-second parts))
    (define others (rest (rest parts)))
    (define parameters (list (name-variable name)))
    (list (if (get-third others) 'collect-set 'collect-list)
      (translate (first others))
      (list 'function parameters (translate-condition (get-second others)))
      (list 'function parameters (translate value)))))

; for_all(n in 0..10, n^2 >= n), or for_all(x, x^2 >= 0) over the real numbers.
(define translate-quantifier
  (function (callee arguments)
    (if (> (count-items arguments) 2)
        (return (translate-quantifier callee
          (list (first arguments) (prepend 'call (prepend callee (rest arguments)))))))
    (if (or (not (= (count-items arguments) 2))
            (not (or (is-symbol (first arguments))
                     (and (is-tree 'in (first arguments)) (is-symbol (get-second (first arguments)))))))
        (fail (join-texts "write " (format-value callee) "(n in 0..10, condition), or "
                          (format-value callee) "(x, condition) for real numbers")))
    (define subject (first arguments))
    (define name (if (is-symbol subject) subject (get-second subject)))
    (list 'decide-quantifier (= callee 'for_all) (list 'quote name)
      (if (is-symbol subject) (name-variable 'reals) (translate (get-third subject)))
      (list 'function (list (name-variable name)) (translate (get-second arguments))))))

(define translate-condition
  (function (tree)
    (if (= tree true) true (list 'check-condition (translate tree)))))

; These take any number of arguments, as one list.
(define variadic-names '(plot plot_complex fractal heatmap plot_spherical gcd pgcd lcm ppcm automaton life
                       ket tensor controlled circuit circuit_state
                       probe sine square diode led npn pnp nmos pmos schematic scope transfer
                       capacitor opamp switch current_probe transformer voltages currents constellation random_bits add_noise
                       sum product mean min max range bode filter butter pzmap zeros
                       fzero integral ode plot_points
                       regression
                       limit minimize maximize market option_plot explore slider grid_map wall
                       circle polygon centroid collinear concyclic convex_hull
                       ik_steps inverse_kinematics train_network
                       vec2 vec3 vec4 translation scaling transform_matrix))

; Functions of a program that replace one of the library, like f(x) = ... named vec3. Their calls
; get plain arguments.
(define replaced-names '())

(define note-replaced-name
  (function (name)
    (if (not (or is-in-function is-loading-library (contains-item replaced-names name)))
        (set replaced-names (prepend name replaced-names)))))

(define translate-call
  (function (callee arguments)
    (if (contains-item replaced-names callee)
        (return (prepend (translate callee) (map-items translate arguments))))
    ; derive(1/x) and integrate(1/x) leave out the variable when there is only one.
    (if (and (or (= callee 'derive) (= callee 'integrate) (= callee 'partfrac)) (= (count-items arguments) 1))
        (list 'call-with-only-variable (translate callee) (translate (first arguments)))
    (if (or (= callee 'for_all) (= callee 'there_exists)) (translate-quantifier callee arguments)
    ; integrate(x^2, x, 0, 1) has bounds.
    (if (and (= callee 'integrate) (= (count-items arguments) 4))
        (prepend 'integrate-between (map-items translate arguments))
    ; solve(x^2 == 4) finds the unknown itself.
    (if (and (= callee 'solve) (= (count-items arguments) 1))
        (list (translate callee) (translate (first arguments)) nothing)
    ; bitplot reads its formula as it was written, because i is the pixel here, not the imaginary unit.
    (if (= callee 'bitplot)
        (if (or (= (count-items arguments) 1) (= (count-items arguments) 4))
            (list (translate callee) (list 'quote (first arguments))
                  (prepend 'list (map-items translate (rest arguments))))
            (fail "write bitplot(formula) or bitplot(formula, i, j, size), like bitplot(xor(i, j) < 20)"))
    ; help(derive) names the function, so derive stays a name instead of its value.
    (if (and (= callee 'help) (= (count-items arguments) 1) (is-symbol (first arguments)))
        (list 'describe-symbol (list 'quote (first arguments)))
    (if (= callee 'clear)
        (if (is-empty arguments) (list (name-variable 'clear)) (fail "write clear alone, without arguments"))
    ; prove(left == right) gets both sides, because a bare true would lose their conditions.
    (if (and (= callee 'prove) (= (count-items arguments) 1) (is-call-to '== (first arguments)))
        (list (translate callee) (prepend 'build-statement (map-items translate (rest (first arguments)))))
    ; draw(a, b) writes the names a and b next to the points.
    (if (= callee 'draw)
        (list (translate callee) (prepend 'list (map-items translate-drawn-argument arguments)))
    (if (contains-item variadic-names callee)
        (list (translate callee) (prepend 'list (map-items translate arguments)))
        (prepend (translate callee)
          (map-items translate (add-default-arguments callee arguments)))))))))))))))

(define translate-drawn-argument
  (function (argument)
    (if (is-symbol argument)
        (list 'list (list 'quote 'named) (list 'quote argument) (translate argument))
        (translate argument))))

; leaky_relu(x) means leaky_relu(x, 1/100). approx(x) means approx(x, 10).
(define default-second-arguments '((leaky_relu 1/100) (elu 1) (approx 10) (log 10) (karnaugh (items)) (map_path "a*") (histogram (items))))

(define add-default-arguments
  (function (callee arguments)
    (define found (keep-items (function (pair) (= (first pair) callee)) default-second-arguments))
    ; from_minterms(cases, unknowns) has no free cases.
    (if (and (= callee 'from_minterms) (= (count-items arguments) 2))
        (return (join-lists arguments (list '(items)))))
    ; rotate(shape, angle, center) turns in the plane, without an axis.
    (if (and (= callee 'rotate) (= (count-items arguments) 3)) (return (join-lists arguments (list nothing))))
    (if (and (= callee 'visit_order) (= (count-items arguments) 2)) (return (join-lists arguments (list "breadth"))))
    (if (and (not (is-empty found)) (= (count-items arguments) 1))
        (join-lists arguments (list (get-second (first found))))
        arguments)))

(define translate-declaration
  (function (declaration)
    (define name (if (is-symbol declaration) declaration (get-second declaration)))
    (check-definition name)
    (list 'define (name-variable name)
      (if (is-symbol declaration)
          (list 'quote name)
          (do
            (define parameters (map-items name-variable (rest (rest declaration))))
            (list 'function parameters
              (list 'build-symbolic-call (list 'quote name) (prepend 'list parameters))))))))

(define translate-function
  (function (name parameters body)
    (check-definition name)
    (note-replaced-name name)
    (list 'define (name-variable name)
      (list 'function (map-items name-variable parameters)
        (translate-body parameters body)))))

; ---- Loops ----

; Each loop gets its own hidden variable, so nested loops over the same name work.
(define loop-count 0)

(define translate-for
  (function (name source body)
    (check-definition name)
    (set loop-count (+ loop-count 1))
    (define build-hidden-name
      (function (label)
        (make-symbol (join-texts "loop-" label "-" (format-value loop-count)))))
    (define next (build-hidden-name "next"))
    (define last (build-hidden-name "last"))
    (define variable (name-variable name))
    (if (is-tree 'range source)
        (list 'do
          (list 'define next (list 'check-loop-bound (translate (get-second source))))
          (list 'define last (list 'check-loop-bound (translate (get-third source))))
          (list 'while (list '<= next last)
            (list 'define variable next)
            (list 'set next (list '+ next 1))
            (translate body)))
        (list 'do
          (list 'define next (list 'get-list-items (translate source)))
          (list 'while (list 'not (list 'is-empty next))
            (list 'define variable (list 'first next))
            (list 'set next (list 'rest next))
            (translate body))))))

; ---- Patterns ----

(define bound-names '())

; Returns code that tests the value that subject computes, and defines the pattern's names.
(define translate-pattern
  (function (pattern subject)
    (if (= pattern '_) true
    (if (is-symbol pattern) (translate-pattern-name pattern subject)
    (if (not (is-list pattern)) (list '= subject pattern)
    (if (and (= (first pattern) '-) (is-number (get-second pattern)))
        (list '= subject (- (get-second pattern)))
    (if (or (= (first pattern) '+) (= (first pattern) '*))
        (list 'and
          (list 'is-call-to (list 'quote (first pattern)) subject)
          (translate-pattern (get-second pattern) (list 'get-second subject))
          (translate-pattern (get-third pattern) (list 'get-other-operands subject)))
    (if (= (first pattern) '^)
        (list 'and
          (list 'is-call-to ''^ subject)
          (translate-pattern (get-second pattern) (list 'get-second subject))
          (translate-pattern (get-third pattern) (list 'get-third subject)))
    (if (and (= (first pattern) 'call) (is-symbol (get-second pattern)))
        (translate-call-pattern (get-second pattern) (rest (rest pattern)) subject)
        (fail "a pattern can use +, *, ^, numbers, names and calls. Write u*v^-1 for u/v"))))))))))

; A name that appears twice must match equal values.
(define translate-pattern-name
  (function (name subject)
    (if (contains-item current-parameters name)
        (fail name "is a parameter, use another name in the pattern"))
    (if (contains-item bound-names name)
        (list '= (name-variable name) subject)
        (do
          (set bound-names (prepend name bound-names))
          (list 'do (list 'define (name-variable name) subject) true)))))

(define translate-call-pattern
  (function (name patterns subject)
    (prepend 'and
      (prepend (list 'is-call-to (list 'quote name) subject)
        (prepend (list '= (list 'count-items subject) (+ (count-items patterns) 1))
          (translate-patterns patterns (list 'rest subject)))))))

; The subject computes a list with one value per pattern.
(define translate-patterns
  (function (patterns subject)
    (define codes '())
    (while (not (is-empty patterns))
      (set codes (prepend (translate-pattern (first patterns) (list 'first subject)) codes))
      (set patterns (rest patterns))
      (set subject (list 'rest subject)))
    (reverse-items codes)))

(define translate-match
  (function (value cases)
    (set loop-count (+ loop-count 1))
    (define subject (make-symbol (join-texts "match-value-" (format-value loop-count))))
    (list 'do
      (list 'define subject (translate value))
      (fold-items
        (function (others case)
          (set bound-names '())
          (define test (translate-pattern (first case) subject))
          (list 'if (list 'and test (translate-condition (get-second case)))
                (translate (get-third case))
                others))
        (list 'fail-match subject)
        (reverse-items cases)))))

; A rule becomes a function that returns (result), or () when the rule does not apply.
(define translate-rule
  (function (call condition result)
    (define name (first call))
    (define patterns (rest call))
    (if (not (is-symbol name)) (fail "a rule starts with a name, like: rule f(x) => x"))
    (if is-in-function (fail "a rule cannot be inside a function"))
    (if (not (has-rules name)) (check-definition name))
    (set bound-names '())
    (define tests (translate-patterns patterns 'rule-arguments))
    (define parameters (map-items name-variable (list-parameter-names (count-items patterns))))
    (list 'do
      (list 'add-rule (list 'quote name) (count-items patterns)
        (list 'function '(rule-arguments)
          (list 'if (prepend 'and (join-lists tests (list (translate-condition condition))))
                (list 'list (translate-body '() result))
                ''())))
      (list 'define (name-variable name)
        (list 'function parameters
          (list 'apply-rules (list 'quote name) (prepend 'list parameters)))))))

(define list-parameter-names
  (function (count)
    (define names '())
    (while (> count 0)
      (set names (prepend (make-symbol (join-texts "argument" (format-value count))) names))
      (set count (- count 1)))
    names))
