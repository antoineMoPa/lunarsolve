; The documentation of the math language: `help derive` in the prompt, and the Docs pane of the
; web page (app/src/api.rs reads list-symbol-docs).
;
; Each library name is documented where it is defined. In lisp, right above its define:
;
;   (document 'mod "Integers" "mod(a, n)" "The remainder of a divided by n."
;     '(("a" "an integer") ("n" "the divisor"))
;     "mod(-7, 3)")
;
; In math, with ## lines above a function or a rule. The signature comes from the function:
;
;   ## Multiplies out products and integer powers.
;   ## formula: the formula to expand
;   ## example: unknown x; expand((x + 1)^3)
;   ## group: Calculus
;   function expand(formula)
;
; A rule writes its signature first: ## derive(formula, unknown). A helper says ## internal:
; the Docs pane does not list it, and it needs only a summary.
;
; While the library loads, each entry needs a group and a summary, and each parameter of its
; signature needs a line. Session::load_library refuses a library with an undocumented name.
; Programs use ## too, for their own functions: help then shows them.

(load "lists.lisp")

; Newest first: (name group signature summary (("parameter" "what it is")...) example)
(define symbol-docs '())

; True until the library has loaded.
(define requires-complete-docs true)

(define document
  (function (name group signature summary parameters example)
    (define doc (list name group signature summary parameters example))
    (if requires-complete-docs (check-doc doc))
    (set symbol-docs
      (prepend doc (keep-items (function (old) (not (= (first old) name))) symbol-docs)))
    nothing))

(define list-symbol-docs (function () (reverse-items symbol-docs)))

(define list-documented-names (function () (map-items first symbol-docs)))

; ---- Texts ----

; The first position at or after start where searched begins, or -1.
(define find-text
  (function (text searched start)
    (define size (count-items searched))
    (define position start)
    (define found -1)
    (while (and (= found -1) (<= (+ position size) (count-items text)))
      (if (= (slice-text text position (+ position size)) searched) (set found position))
      (set position (+ position 1)))
    found))

(define split-text
  (function (text separator)
    (define parts '())
    (define start 0)
    (define next (find-text text separator 0))
    (while (>= next 0)
      (set parts (prepend (slice-text text start next) parts))
      (set start (+ next (count-items separator)))
      (set next (find-text text separator start)))
    (reverse-items (prepend (slice-text text start (count-items text)) parts))))

(define starts-with-text
  (function (text prefix)
    (and (>= (count-items text) (count-items prefix))
         (= (slice-text text 0 (count-items prefix)) prefix))))

(define is-blank-character
  (function (character) (or (= character " ") (= character "\t") (= character "\r"))))

(define trim-text
  (function (text)
    (define start 0)
    (define end (count-items text))
    (while (and (< start end) (is-blank-character (get-character text start))) (set start (+ start 1)))
    (while (and (> end start) (is-blank-character (get-character text (- end 1)))) (set end (- end 1)))
    (slice-text text start end)))

(define join-with-commas
  (function (texts)
    (if (is-empty texts) ""
        (fold-items (function (joined text) (join-texts joined ", " text)) (first texts) (rest texts)))))

; ---- Checks ----

; "gcd(a, b, ...)" -> ("a" "b" "..."). A signature without parentheses has none.
(define list-signature-parameters
  (function (signature)
    (define open (find-text signature "(" 0))
    (define close (if (< open 0) -1 (find-text signature ")" open)))
    (if (< close 0) '()
        (keep-items (function (parameter) (not (= parameter "")))
          (map-items trim-text (split-text (slice-text signature (+ open 1) close) ","))))))

; A line like ("start, end" "the range") documents two parameters.
(define list-documented-parameters
  (function (parameters)
    (fold-items (function (names parameter)
                  (join-lists names (map-items trim-text (split-text (first parameter) ","))))
                '() parameters)))

(define check-doc
  (function (doc)
    (define name (format-value (first doc)))
    (define group (get-second doc))
    (define fields (rest (rest doc)))
    (if (= group "") (fail "document the group of" name "with a line like ## group: Calculus"))
    (if (= (get-second fields) "") (fail "document what" name "does"))
    (if (not (= group "Internal"))
        (do
          (define documented (list-documented-parameters (get-third fields)))
          (define missing
            (keep-items (function (parameter) (not (contains-item documented parameter)))
                        (list-signature-parameters (first fields))))
          (if (not (is-empty missing))
              (fail "document the parameter" (first missing) "of" name))))))

; ---- ## comments ----

; Lines of ## above a function, a rule or a value. parameters is false for a rule or a value.
(define document-from-comments
  (function (name parameters lines)
    (define call-start (join-texts (format-value name) "("))
    (define signature
      (if (is-list parameters)
          (join-texts call-start (join-with-commas (map-items format-value parameters)) ")")
          (format-value name)))
    (define group (if requires-complete-docs "" "Your functions"))
    (define summary "")
    (define example "")
    (define documented '())
    (while (not (is-empty lines))
      (define line (first lines))
      (define colon (find-text line ": " 0))
      (define key (if (< colon 0) "" (slice-text line 0 colon)))
      (define value (if (< colon 0) "" (slice-text line (+ colon 2) (count-items line))))
      (if (= line "") nothing
      (if (starts-with-text line call-start) (set signature line)
      (if (= line "internal") (set group "Internal")
      (if (= key "group") (set group value)
      (if (= key "example") (set example value)
      (if (contains-item (list-signature-parameters signature) key)
          (set documented (prepend (list key value) documented))
          (set summary (if (= summary "") line (join-texts summary " " line)))))))))
      (set lines (rest lines)))
    (document name group signature summary (reverse-items documented) example)))

; ---- Showing ----

(define find-symbol-doc
  (function (name)
    (define found (keep-items (function (doc) (= (first doc) name)) symbol-docs))
    (if (is-empty found) nothing (first found))))

(define pad-text
  (function (text width)
    (while (< (count-items text) width) (set text (join-texts text " ")))
    text))

; derive(formula, unknown)
;   The derivative of formula.
;
;   formula  what to derive
;   ...
(define format-symbol-doc
  (function (doc)
    (define fields (rest (rest doc)))
    (define parameters (get-third fields))
    (define example (first (rest (rest (rest fields)))))
    (define width
      (fold-items (function (widest parameter) (if (> (count-items (first parameter)) widest)
                                                   (count-items (first parameter)) widest))
                  0 parameters))
    (define text (join-texts (first fields) "\n  " (get-second fields)))
    (if (not (is-empty parameters)) (set text (join-texts text "\n")))
    (while (not (is-empty parameters))
      (define parameter (first parameters))
      (set text (join-texts text "\n  " (pad-text (first parameter) width) "  " (get-second parameter)))
      (set parameters (rest parameters)))
    (if (= example "") text (join-texts text "\n\n  Example: " example))))

; help derive, help(derive).
(define describe-symbol
  (function (name)
    (define doc (find-symbol-doc name))
    (if (not (= doc nothing)) (format-symbol-doc doc)
        (join-texts "no help for " (format-value name) ". help alone lists the functions"))))
