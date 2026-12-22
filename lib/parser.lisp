; Turns math text into a tree.
;
; Expressions, from the loosest to the tightest:
; a iff b | a implies b | a or b | a and b | not a | a == b, a in b | a..b | a + b | a * b, a / b, a // b, a .* b, a ./ b | -a | a ^ b, a .^ b | f(a) list[1] v.x
;   So -x^2 is -(x^2), and 2^3^2 is 2^(3^2).
;   A number multiplies what follows it: 2x^2 is 2*(x^2), and 2(x + 1) is 2*(x + 1).
;
; Trees:
;   1  "text"  true  nothing  x              values and names
;   (+ a b) (- a) (== a b) (and a b)...   operators
;   (call f arguments...)  (items a...)  (index list position)  (component v "xy")
;   (unknown declarations...)  (assign x value)  (function f (parameters...) body)
;   (return value)  (if condition then else)  (while condition body)
;   (set-items a...)                      {a, b}
;   (collect value x source condition braces)   [k^2 for k in 1..5 if k != 3], or with { }
;   (range first last)                    1..5, the list [1, 2, 3, 4, 5]
;   (for x source body)                   source is an expression. A range counts without a list
;   (match value (pattern condition body)...)
;   (rule (call f patterns...) condition result)
;   (block statements...)
;   (documented (lines...) statement)    ## lines above a statement

(load "tokenizer.lisp")

; The parser is not reentrant: it keeps its place here.
(define remaining-tokens '())
(define quantifier-parse-depth 0)
(define parsing-let-binding false)

(define parse-math
  (function (text)
    (set quantifier-parse-depth 0)
    (set parsing-let-binding false)
    (set remaining-tokens (read-tokens text))
    (define program (parse-block '()))
    (if (not (= (first (peek-token)) 'end)) (reject-token "a statement"))
    program))

; ---- Tokens ----

(define peek-token (function () (first remaining-tokens)))

; Never moves past the end token.
(define take-token
  (function ()
    (define token (peek-token))
    (if (not (= (first token) 'end)) (set remaining-tokens (rest remaining-tokens)))
    token))

(define reject-token
  (function (expected)
    (define token (peek-token))
    (fail-at-line (get-third token)
      (join-texts "expected " expected ", found " (format-value (get-second token))))))

(define is-next
  (function (kind value)
    (define token (peek-token))
    (and (= (first token) kind) (= (get-second token) value))))

; Takes the token and returns true, only if it is the next one.
(define accept-token
  (function (kind value)
    (if (is-next kind value) (do (take-token) true) false)))

(define expect-token
  (function (kind value)
    (if (not (accept-token kind value)) (reject-token (format-value value)))))

(define expect-name
  (function ()
    (if (not (= (first (peek-token)) 'name)) (reject-token "a name"))
    (get-second (take-token))))

(define skip-newlines
  (function () (while (= (first (peek-token)) 'newline) (take-token))))

; ---- Statements ----

; Stops before one of the closing keywords, or at the end of the text.
(define parse-block
  (function (closing-keywords)
    (define statements '())
    (skip-newlines)
    (while (not (is-block-end closing-keywords))
      (set statements (prepend (parse-statement) statements))
      (if (not (or (= (first (peek-token)) 'newline) (is-block-end closing-keywords)))
          (reject-token "an operator or a new line"))
      (skip-newlines))
    (prepend 'block (reverse-items statements))))

(define is-block-end
  (function (closing-keywords)
    (define token (peek-token))
    (or (= (first token) 'end)
        (and (= (first token) 'keyword)
             (contains-item closing-keywords (get-second token))))))

(define parse-closed-block
  (function ()
    (define body (parse-block '(end)))
    (expect-token 'keyword 'end)
    body))

(define parse-statement
  (function ()
    (if (= (first (peek-token)) 'doc) (parse-documented)
    (if (accept-token 'keyword 'unknown) (prepend 'unknown (parse-separated parse-declaration))
    (if (accept-token 'keyword 'function) (parse-function)
    (if (accept-token 'keyword 'return) (parse-return)
    (if (accept-token 'keyword 'if) (parse-if)
    (if (accept-token 'keyword 'while)
        (do (define condition (parse-expression))
            (list 'while condition (parse-closed-block)))
    (if (accept-token 'keyword 'for) (parse-for)
    (if (accept-token 'keyword 'match) (parse-match)
    (if (accept-token 'keyword 'rule) (parse-rule)
    (if (is-help-command) (parse-help)
        (parse-assignment)))))))))))))

; ## lines, then the statement that they document. Alone at the end of a block, they do nothing.
(define parse-documented
  (function ()
    (define lines '())
    (while (= (first (peek-token)) 'doc)
      (set lines (prepend (get-second (take-token)) lines))
      (skip-newlines))
    (if (is-block-end '(end else elseif)) '(block)
        (list 'documented (reverse-items lines) (parse-statement)))))

; help derive, or help for: help, then one name or keyword. help alone stays a value.
(define is-help-command
  (function ()
    (and (is-next 'name 'help)
         (contains-item '(name keyword) (first (get-second remaining-tokens))))))

(define parse-help
  (function ()
    (take-token)
    (list 'help (get-second (take-token)))))

(define parse-separated
  (function (parse-item)
    (define items (list (parse-item)))
    (while (accept-token 'sign ",") (set items (prepend (parse-item) items)))
    (reverse-items items)))

; Parses items up to a closing sign. The opening one is already taken.
(define parse-enclosed
  (function (parse-item closing-sign)
    (if (accept-token 'sign closing-sign) '()
        (do
          (define items (parse-separated parse-item))
          (expect-token 'sign closing-sign)
          items))))

; x, or g(x) for a function that stays symbolic
(define parse-declaration
  (function ()
    (define name (expect-name))
    (if (accept-token 'sign "(")
        (prepend 'call (prepend name (parse-enclosed expect-name ")")))
        name)))

(define parse-function
  (function ()
    (define name (expect-name))
    (expect-token 'sign "(")
    (define parameters (parse-enclosed expect-name ")"))
    (list 'function name parameters (parse-closed-block))))

(define parse-return
  (function ()
    (if (or (= (first (peek-token)) 'newline) (is-block-end '(end else elseif)))
        '(return (block))
        (list 'return (parse-expression)))))

(define parse-if
  (function ()
    (define condition (parse-expression))
    (define then (parse-block '(elseif else end)))
    (if (accept-token 'keyword 'elseif) (list 'if condition then (parse-if))
    (if (accept-token 'keyword 'else) (list 'if condition then (parse-closed-block))
        (do (expect-token 'keyword 'end) (list 'if condition then '(block)))))))

(define parse-for
  (function ()
    (define name (expect-name))
    (expect-token 'keyword 'in)
    (define source (parse-expression))
    (list 'for name source (parse-closed-block))))

(define parse-condition
  (function () (if (accept-token 'keyword 'if) (parse-expression) true)))

(define parse-match
  (function ()
    (define value (parse-expression))
    (define cases '())
    (skip-newlines)
    (while (not (is-block-end '(end)))
      (define pattern (parse-expression))
      (define condition (parse-condition))
      (expect-token 'sign "=>")
      (set cases (prepend (list pattern condition (parse-statement)) cases))
      (if (not (is-block-end '(end)))
          (if (= (first (peek-token)) 'newline) (skip-newlines) (reject-token "a new line"))))
    (expect-token 'keyword 'end)
    (prepend 'match (prepend value (reverse-items cases)))))

(define parse-rule
  (function ()
    (define pattern (parse-postfix))
    (if (not (is-tree 'call pattern))
        (reject-token "a rule like: rule f(u + v) => f(u) + f(v)"))
    (define condition (parse-condition))
    (expect-token 'sign "=>")
    (list 'rule pattern condition (parse-expression))))

; x = value, f(x) = value, or an expression
(define parse-assignment
  (function ()
    (define target (parse-expression))
    (if (not (is-next 'sign "=")) target
    (if (is-symbol target)
        (do (take-token) (list 'assign target (parse-expression)))
    (if (and (is-tree 'call target)
             (not (has-item (function (item) (not (is-symbol item))) (rest target))))
        (do (take-token)
            (list 'function (get-second target) (rest (rest target)) (parse-expression)))
        (reject-token "x = value or f(x) = value. Write == for an equation"))))))

(define is-tree
  (function (kind tree) (and (is-list tree) (= (first tree) kind))))

; ---- Expressions ----

; Parses operands separated by any of the operators, grouped from the left.
(define parse-operations
  (function (kind operators parse-operand)
    (define left (parse-operand))
    (while (and (= (first (peek-token)) kind)
                (contains-item operators (get-second (peek-token))))
      (define operator (make-symbol (format-value (get-second (take-token)))))
      (set left (list operator left (parse-operand))))
    left))

(define parse-expression
  (function () (parse-operations 'keyword '(iff) parse-implication)))

; p implies q implies r is p implies (q implies r).
(define parse-implication
  (function ()
    (define left (parse-or))
    (if (accept-token 'keyword 'implies) (list 'implies left (parse-implication)) left)))

(define parse-or
  (function () (parse-operations 'keyword '(or) parse-and)))

(define parse-and
  (function () (parse-operations 'keyword '(and) parse-not)))

(define parse-not
  (function ()
    (if (accept-token 'keyword 'not) (list 'not (parse-not)) (parse-comparison))))

(define comparison-signs '("==" "!=" "<" "<=" ">" ">="))

; Only one comparison: a < b < c is an error.
(define parse-comparison
  (function ()
    (define left (parse-range))
    (if (and (= (first (peek-token)) 'sign)
             (or (contains-item comparison-signs (get-second (peek-token)))
                 (and (> quantifier-parse-depth 0) (is-next 'sign "="))))
        (do (define sign (get-second (take-token)))
            (define operator (make-symbol (if (= sign "=") "==" sign)))
            (list operator left (parse-range)))
    (if (and (not parsing-let-binding) (accept-token 'keyword 'in)) (list 'in left (parse-range))
        left))))

; 1..n + 1 is 1..(n + 1).
(define parse-range
  (function ()
    (define start (parse-sum))
    (if (accept-token 'sign "..") (list 'range start (parse-sum)) start)))

(define parse-sum (function () (parse-operations 'sign '("+" "-") parse-product)))

(define parse-product
  (function ()
    (define left (finish-scaled (parse-unary)))
    (while (or (is-next 'sign "*") (is-next 'sign "/") (is-next 'sign "//")
               (is-next 'sign ".*") (is-next 'sign "./"))
      (define operator (make-symbol (get-second (take-token))))
      (define right (parse-unary))
      (if (not (contains-item '("*" ".*") (format-value operator))) (reject-scaled right "a/(2*x) or (a/2)*x"))
      (set left (list operator left (finish-scaled right))))
    left))

; 2x is (scaled 2 x) until we know what stands before it, because 1/2x and x^2y are unclear.
(define is-scaled
  (function (tree)
    (or (is-tree 'scaled tree)
        (and (is-tree '- tree) (= (count-items tree) 2) (is-scaled (get-second tree))))))

(define finish-scaled
  (function (tree)
    (if (is-tree 'scaled tree) (prepend '* (rest tree))
    (if (is-scaled tree) (list '- (finish-scaled (get-second tree)))
        tree))))

(define reject-scaled
  (function (tree suggestion)
    (if (is-scaled tree)
        (fail-at-line (get-third (peek-token))
          (join-texts "this is unclear, use parentheses like " suggestion)))))

(define parse-unary
  (function ()
    (if (accept-token 'sign "-") (list '- (parse-unary)) (parse-power))))

(define parse-power
  (function ()
    (define base (parse-postfix))
    (if (or (is-next 'sign "^") (is-next 'sign ".^"))
        (do (define operator (make-symbol (get-second (take-token))))
            (define exponent (parse-unary))
            (reject-scaled exponent "a^(2*x) or (a^2)*x")
            (list operator base exponent))
    (if (and (is-number base) (or (is-next 'sign "(") (= (first (peek-token)) 'times)))
        (do (if (= (first (peek-token)) 'times) (take-token))
            (list 'scaled base (parse-power)))
        base))))

(define parse-postfix
  (function ()
    (define tree (parse-atom))
    (while (and (not (and (is-number tree) (not (is-next 'sign "["))))
                (or (is-next 'sign "(") (is-next 'sign "[") (is-next 'sign ".")))
      (if (accept-token 'sign ".")
          (if (= (first (peek-token)) 'name)
              (set tree (list 'component tree (format-value (get-second (take-token)))))
              (reject-token "a component like v.x"))
      (if (accept-token 'sign "[")
          (do (set tree (list 'index tree (parse-expression)))
              (expect-token 'sign "]"))
          (do (take-token)
              (set tree
                (prepend 'call (prepend tree (parse-enclosed parse-nested-expression ")"))))))))
    tree))

; A quantifier binds through the rest of its expression; parentheses end its scope.
(define parse-real-quantifier
  (function ()
    (define callee (if (= (get-second (take-token)) "∀") 'for_all 'there_exists))
    (define names (parse-separated expect-name))
    (expect-token 'sign ":")
    (skip-newlines)
    (set quantifier-parse-depth (+ quantifier-parse-depth 1))
    (define body (parse-expression))
    (set quantifier-parse-depth (- quantifier-parse-depth 1))
    (fold-items (function (inside name) (list 'call callee name inside))
                body (reverse-items names))))

; Parentheses and call arguments delimit their own expressions, so membership
; inside them cannot consume the `in` that ends a surrounding let binding.
(define parse-nested-expression
  (function ()
    (define outer parsing-let-binding)
    (set parsing-let-binding false)
    (define value (parse-expression))
    (set parsing-let-binding outer)
    value))

; Local definitions share a lexical scope and may refer to earlier definitions.
(define parse-let
  (function ()
    (define bindings '())
    (define more true)
    (while more
      (define name (expect-name))
      (define parameters (if (accept-token 'sign "(") (parse-enclosed expect-name ")") nothing))
      (expect-token 'sign "=")
      (define outer parsing-let-binding)
      (set parsing-let-binding true)
      (define value (parse-expression))
      (set parsing-let-binding outer)
      (set bindings (prepend (if (= parameters nothing) (list 'assign name value)
                                (list 'function name parameters value)) bindings))
      (set more (accept-token 'sign ","))
      (skip-newlines))
    (expect-token 'keyword 'in)
    (skip-newlines)
    (list 'local (prepend 'block (join-lists (reverse-items bindings) (list (parse-expression)))))))

(define parse-partial
  (function ()
    (expect-token 'sign "(")
    (define name (expect-name))
    (expect-token 'sign ":")
    (define value (parse-expression))
    (expect-token 'sign ")")
    (list 'call 'derive value name)))

(define parse-atom
  (function ()
    (if (or (is-next 'sign "∀") (is-next 'sign "∃")) (return (parse-real-quantifier)))
    (if (accept-token 'keyword 'let) (return (parse-let)))
    (if (accept-token 'sign "∂") (return (parse-partial)))
    (define kind (first (peek-token)))
    (if (or (= kind 'value) (= kind 'name)) (get-second (take-token))
    (if (accept-token 'sign "(")
        (do (define inside (parse-nested-expression))
            (expect-token 'sign ")")
            inside)
    (if (accept-token 'sign "[") (parse-collection 'items "]")
    (if (accept-token 'sign "{") (parse-collection 'set-items "}")
        (reject-token "a value, a name or (")))))))

; [a, b], or [k^2 for k in 1..5 if k != 3]. The opening sign is already taken.
(define parse-collection
  (function (kind closing-sign)
    (if (accept-token 'sign closing-sign) (return (list kind)))
    (define value (parse-expression))
    (if (accept-token 'keyword 'for)
        (do
          (define name (expect-name))
          (expect-token 'keyword 'in)
          (define source (parse-expression))
          (define condition (parse-condition))
          (expect-token 'sign closing-sign)
          (return (list 'collect value name source condition (= kind 'set-items)))))
    (define items (list value))
    (while (accept-token 'sign ",") (set items (prepend (parse-expression) items)))
    (expect-token 'sign closing-sign)
    (prepend kind (reverse-items items))))
