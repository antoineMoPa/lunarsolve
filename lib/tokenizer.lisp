; Splits math text into tokens: (kind value line)
;
;   value    a number, a text, true, false or nothing
;   name     a symbol
;   keyword  a symbol
;   sign     a text: "+" "==" "(" ...
;   times    the missing * in 2x
;   doc      the text of a ## line, which documents the function below it
;   newline  ends a statement; also written ; and left out inside ( ) and [ ]
;   end      always the last token

(load "lists.lisp")
(load "docs.lisp")

(define keywords
  '(unknown function return if elseif else while for in match rule end and or not implies iff let))

; The keywords that start something. The others (end, in, else, elseif) belong to them.
(define documented-keywords '(unknown function return if while for match rule and or not implies iff in let))

(document 'unknown "Language" "unknown x, y" "Declares names to calculate with, like x in x + x."
  '(("x, y" "the names"))
  "unknown x; x + x")

(document 'let "Language" "let name = value in expression" "Local values or functions, separated by commas. They are visible only inside this expression."
  '(("name" "a local name, or f(x) for a local function")
    ("value" "the value or function body")
    ("expression" "the result, using the local definitions"))
  "let f(x) = x^2, a = 3 in f(a)")

(document 'function "Language" "function name(parameters) ... end" "Defines a function of several lines. f(n) = formula defines a short one."
  '(("parameters" "the names of the arguments"))
  "f(n) = n^2 + 1; f(5)")

(document 'return "Language" "return value" "Ends a function and gives its value."
  '(("value" "what the function gives"))
  "")

(document 'if "Language" "if condition ... elseif ... else ... end" "Runs the lines of the first condition that holds."
  '(("condition" "a comparison, true or false"))
  "")

(document 'while "Language" "while condition ... end" "Repeats the lines while condition holds."
  '(("condition" "a comparison, true or false"))
  "")

(document 'for "Language" "for k in first..last ... end" "Repeats the lines for each number, or each item of a list."
  '(("k" "the name that takes each value")
   ("first..last" "a range like 1..5, or a list"))
  "")

(document 'match "Language" "match value ... end" "Picks the first pattern that fits value."
  '(("value" "the formula to take apart"))
  "")

(document 'rule "Language" "rule f(pattern) if condition => result" "Teaches a function a new case, like the rules of derive."
  '(("pattern" "names that fit any formula")
   ("condition" "when the rule applies. Optional")
   ("result" "what the call becomes"))
  "")

(document 'and "Language" "a and b" "True when both conditions hold. b is not checked when a is false. Unknowns stay: p and q."
  '(("a, b" "comparisons, true, false, or unknowns"))
  "1 < 2 and 2 < 3")

(document 'or "Language" "a or b" "True when one of the conditions holds. b is not checked when a is true. Unknowns stay: p or q."
  '(("a, b" "comparisons, true, false, or unknowns"))
  "1 > 2 or 2 < 3")

(document 'not "Language" "not a" "True when the condition does not hold."
  '(("a" "a comparison, true or false"))
  "not 1 > 2")

(document 'implies "Logic" "a implies b" "False only when a is true and b is false."
  '(("a, b" "conditions, or unknowns that stand for true or false"))
  "unknown p, q; truth_table(p implies q)")

(document 'iff "Logic" "a iff b" "True when a and b are both true or both false."
  '(("a, b" "conditions, or unknowns that stand for true or false"))
  "unknown p, q; truth_table(p iff q)")

(document 'in "Sets" "x in set" "True when the set or the list holds x. Also the second word of a for loop."
  '(("x" "any value")
   ("set" "a set, a list or an interval"))
  "2 in {1, 2, 3}")


; ** is another way to write ^
; // is the whole-number division
; .* ./ .^ work item by item
(define two-character-signs '("**" "==" "!=" "<=" ">=" "=>" ".." "//" ".*" "./" ".^"))

(define one-character-signs '("+" "-" "*" "/" "^" "=" "<" ">" "(" ")" "[" "]" "{" "}" "," "." ":" "∀" "∃" "∂"))

(define is-digit
  (function (character) (and (>= character "0") (<= character "9"))))

(define is-letter
  (function (character)
    (or (and (>= character "a") (<= character "z"))
        (and (>= character "A") (<= character "Z"))
        (= character "π"))))

(define is-name-character
  (function (character)
    (or (is-letter character) (is-digit character) (= character "_"))))

(define fail-at-line
  (function (line message)
    (fail (join-texts "line " (format-value line) ": " message))))

; Returns the first position whose character is not accepted.
(define skip-characters
  (function (text position accept)
    (while (and (< position (count-items text)) (accept (get-character text position)))
      (set position (+ position 1)))
    position))

; Returns "" past the end.
(define peek-text
  (function (text start end)
    (if (> end (count-items text)) "" (slice-text text start end))))

; 1..5 is a range, so a dot belongs to the number only before a digit.
(define find-number-end
  (function (text position)
    (define end (skip-characters text position is-digit))
    (define decimals (peek-text text end (+ end 2)))
    (if (and (not (= decimals ""))
             (= (get-character decimals 0) ".")
             (is-digit (get-character decimals 1)))
        (skip-characters text (+ end 1) is-digit)
        end)))

; 4.7e3 and 1e-6: the length of the exponent after a number, or 0. 2e alone is 2*e.
(define find-exponent-length
  (function (text position)
    (define mark (peek-text text position (+ position 1)))
    (define sign (peek-text text (+ position 1) (+ position 2)))
    (define start (if (or (= sign "-") (= sign "+")) (+ position 2) (+ position 1)))
    (define digit (peek-text text start (+ start 1)))
    (if (and (or (= mark "e") (= mark "E")) (not (= digit "")) (is-digit digit))
        (- (skip-characters text start is-digit) position)
        0)))

; "1e-6" -> 1/1000000, exact.
(define parse-scientific-number
  (function (mantissa exponent)
    (define sign (get-character exponent 0))
    (define digits (if (or (= sign "-") (= sign "+")) (slice-text exponent 1 (count-items exponent)) exponent))
    (define scale 1)
    (define power (parse-number digits))
    (while (> power 0)
      (set scale (* scale 10))
      (set power (- power 1)))
    (if (= sign "-") (/ (parse-number mantissa) scale) (* (parse-number mantissa) scale))))

(define build-word-token
  (function (word line)
    (define name (make-symbol word))
    (if (= word "true") (list 'value true line)
    (if (= word "false") (list 'value false line)
    (if (= word "nothing") (list 'value nothing line)
        (list (if (contains-item keywords name) 'keyword 'name) name line))))))

(define read-tokens
  (function (text)
    (define tokens '())
    (define position 0)
    (define line 1)
    (define open-brackets 0)
    (while (< position (count-items text))
      (define character (get-character text position))
      (define end (+ position 1))
      (if (or (= character " ") (= character "\t") (= character "\r")) nothing
      (if (or (= character "\n") (= character ";"))
          (do
            (if (<= open-brackets 0)
                (set tokens (prepend (list 'newline "the end of the line" line) tokens)))
            (if (= character "\n") (set line (+ line 1))))
      (if (= character "#")
          (do
            (set end (skip-characters text position (function (next) (not (= next "\n")))))
            ; ## starting a line documents what follows. Elsewhere it is a comment.
            (if (and (= (peek-text text position (+ position 2)) "##") (<= open-brackets 0)
                     (or (is-empty tokens) (= (first (first tokens)) 'newline)))
                (set tokens
                  (prepend (list 'doc (trim-text (slice-text text (+ position 2) end)) line) tokens))))
      (if (= character "\"")
          (do
            (define close
              (skip-characters text end
                (function (next) (not (or (= next "\"") (= next "\n"))))))
            (if (not (= (peek-text text close (+ close 1)) "\""))
                (fail-at-line line "a \" is never closed"))
            (set tokens (prepend (list 'value (slice-text text end close) line) tokens))
            (set end (+ close 1)))
      (if (is-digit character)
          (do
            (set end (find-number-end text position))
            (define number (slice-text text position end))
            (define exponent-length (find-exponent-length text end))
            (define value
              (if (> exponent-length 0)
                  (parse-scientific-number number (slice-text text (+ end 1) (+ end exponent-length)))
                  (parse-number number)))
            (set end (+ end exponent-length))
            (define word (slice-text text end (skip-characters text end is-name-character)))
            (set tokens (prepend (list 'value value line) tokens))
            (if (and (not (= word "")) (= (first (build-word-token word line)) 'name))
                (set tokens (prepend (list 'times word line) tokens))))
      (if (or (is-letter character) (= character "_"))
          (do
            (set end (skip-characters text position is-name-character))
            (set tokens
              (prepend (build-word-token (slice-text text position end) line) tokens)))
          (do
            (if (contains-item two-character-signs (peek-text text position (+ position 2)))
                (set end (+ position 2))
            (if (not (contains-item one-character-signs character))
                (fail-at-line line (join-texts "unexpected character " character))))
            (if (contains-item '("(" "[" "{") character)
                (set open-brackets (+ open-brackets 1)))
            (if (contains-item '(")" "]" "}") character)
                (set open-brackets (- open-brackets 1)))
            (define sign (slice-text text position end))
            (set tokens
              (prepend (list 'sign (if (= sign "**") "^" sign) line) tokens)))))))))
      (set position end))
    (reverse-items (prepend (list 'end "the end" line) tokens))))

; For the REPL: true while a block or a bracket is still open.
(define needs-more-lines
  (function (text)
    (define open-items 0)
    ; The for of [k^2 for k in 1..5] opens no block.
    (define open-brackets 0)
    ; An if that does not start a statement is a condition on a match case or a rule.
    (define starts-statement true)
    ; help for names the keyword, so it opens no block.
    (define follows-help false)
    (define tokens (read-tokens text))
    (while (not (is-empty tokens))
      (define kind (first (first tokens)))
      (define value (get-second (first tokens)))
      (if (and (= kind 'keyword) (not follows-help))
          (do
            (if (or (contains-item '(function while for match) value)
                    (and (= value 'if) starts-statement))
                (if (= open-brackets 0) (set open-items (+ open-items 1))))
            (if (= value 'end) (set open-items (- open-items 1)))))
      (if (= kind 'sign)
          (do
            (if (contains-item '("(" "[" "{") value) (set open-brackets (+ open-brackets 1)))
            (if (contains-item '(")" "]" "}") value) (set open-brackets (- open-brackets 1)))))
      (set follows-help (and starts-statement (= kind 'name) (= value 'help)))
      (set starts-statement
        (or (= kind 'newline)
            (and (= kind 'sign) (= value "=>"))
            (and (= kind 'keyword) (= value 'else))))
      (set tokens (rest tokens)))
    (or (> open-items 0) (> open-brackets 0))))
