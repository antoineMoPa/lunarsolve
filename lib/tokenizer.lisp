; Splits math text into tokens: (kind value line)
;
;   value    a number, a text, true, false or nothing
;   name     a symbol
;   keyword  a symbol
;   sign     a text: "+" "==" "(" ...
;   times    the missing * in 2x
;   newline  ends a statement; also written ; and left out inside ( ) and [ ]
;   end      always the last token

(load "lists.lisp")

(define keywords
  '(unknown function return if elseif else while for in match rule end and or not))

; ** is another way to write ^
; // is the whole-number division
(define two-character-signs '("**" "==" "!=" "<=" ">=" "=>" ".." "//"))

(define one-character-signs '("+" "-" "*" "/" "^" "=" "<" ">" "(" ")" "[" "]" ","))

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
          (set end (skip-characters text position (function (next) (not (= next "\n")))))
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
            (define word (slice-text text end (skip-characters text end is-name-character)))
            (set tokens (prepend (list 'value (parse-number number) line) tokens))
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
            (if (or (= character "(") (= character "["))
                (set open-brackets (+ open-brackets 1)))
            (if (or (= character ")") (= character "]"))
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
    ; An if that does not start a statement is a condition on a match case or a rule.
    (define starts-statement true)
    (define tokens (read-tokens text))
    (while (not (is-empty tokens))
      (define kind (first (first tokens)))
      (define value (get-second (first tokens)))
      (if (= kind 'keyword)
          (do
            (if (or (contains-item '(function while for match) value)
                    (and (= value 'if) starts-statement))
                (set open-items (+ open-items 1)))
            (if (= value 'end) (set open-items (- open-items 1)))))
      (if (= kind 'sign)
          (do
            (if (or (= value "(") (= value "[")) (set open-items (+ open-items 1)))
            (if (or (= value ")") (= value "]")) (set open-items (- open-items 1)))))
      (set starts-statement
        (or (= kind 'newline)
            (and (= kind 'sign) (= value "=>"))
            (and (= kind 'keyword) (= value 'else))))
      (set tokens (rest tokens)))
    (> open-items 0)))
