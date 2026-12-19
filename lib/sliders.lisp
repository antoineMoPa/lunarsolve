; price = slider(100, 50, 150): the web page shows a slider under the cell, and moving it
; rewrites the first number in the source (webui/src/sliders). Here it is only that number.

(load "library.lisp")

(document 'slider "Language" "slider(value, start, end, step)" "A number with a slider in the web page: name = slider(100, 50, 150). Moving it runs the notebook again."
  '(("value" "the value now. The slider changes it in the cell")
    ("start, end" "its ends")
    ("step" "the smallest move. Optional"))
  "price = slider(100, 50, 150); 2*price")

(define math:slider
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 3) (> count 4) (has-item (function (value) (not (is-number value))) arguments))
        (fail "write slider(value, start, end), or slider(value, start, end, step), with numbers"))
    (if (>= (get-second arguments) (get-third arguments)) (fail "slider needs a start below its end"))
    (if (or (< (first arguments) (get-second arguments)) (> (first arguments) (get-third arguments)))
        (fail (join-texts "slider needs a value from " (format-math (get-second arguments)) " to "
                          (format-math (get-third arguments)) ", got " (format-math (first arguments)))))
    (first arguments)))
