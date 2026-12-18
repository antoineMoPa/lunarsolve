; Digital filter design. A designed filter is the list [b, a, rate]: filter(f, signal) runs it,
; and bode(f) draws its response.
;
; butter: the analog Butterworth filter, made digital by the bilinear transform
; s = 2*rate*(1 - q)/(1 + q), with q = z^-1. The cutoff is prewarped, so the digital filter is
; at -3 dB exactly at the cutoff: W = tan(pi*cutoff/rate). The analog poles pair into sections
; s^2 + 2*W*sin(angle)*s + W^2, plus s + W when the order is odd. Each section becomes a
; polynomial of q, and their product is the filter.

(define butter-digits 20)
(define maximum-butter-order 12)

; Products of polynomials, as lisp lists from the power 0 up.
(define multiply-coefficient-lists
  (function (left right)
    (define result '())
    (define shift '())
    (while (not (is-empty left))
      (define scaled (join-lists shift (map-items (function (c) (* (first left) c)) right)))
      (set result (add-coefficient-lists result scaled))
      (set shift (prepend 0 shift))
      (set left (rest left)))
    result))

(define add-coefficient-lists
  (function (left right)
    (define sum '())
    (while (or (not (is-empty left)) (not (is-empty right)))
      (set sum (prepend (+ (if (is-empty left) 0 (first left)) (if (is-empty right) 0 (first right))) sum))
      (if (not (is-empty left)) (set left (rest left)))
      (if (not (is-empty right)) (set right (rest right))))
    (reverse-items sum)))

(define approximate-number
  (function (formula) (approximate-formula formula butter-digits)))

; One section: (numerator denominator), polynomials of q. size is the angle's sine, or nothing
; for the first-order section.
(define build-butter-section
  (function (warped sine is-high)
    (define w2 (* warped warped))
    (if (= sine nothing)
        (list (if is-high (list 1 -1) (list warped warped))
              (list (+ 1 warped) (- warped 1)))
        (list (if is-high (list 1 -2 1) (list w2 (* 2 w2) w2))
              (list (+ 1 (* 2 warped sine) w2) (- (* 2 w2) 2) (+ (- 1 (* 2 warped sine)) w2))))))

(document 'butter "Signal" "butter(order, cutoff, rate, kind)" "A digital Butterworth filter, as [b, a, rate]: flat in its pass band, -3 dB at the cutoff. Run it with filter(f, signal), draw it with bode(f)."
  '(("order" "1 to 12: how steep. Each order adds -20 dB per decade")
   ("cutoff" "the cutoff frequency in Hz, below rate/2")
   ("rate" "the sample rate in Hz")
   ("kind" "optional: \"low\" (the default) keeps low frequencies, \"high\" keeps high ones"))
  "butter(2, 100, 8000)")

(define math:butter
  (function (arguments)
    (define count (count-items arguments))
    (if (or (< count 3) (> count 4))
        (fail "write butter(order, cutoff, rate), like butter(2, 100, 8000)"))
    (define order (first arguments))
    (define cutoff (get-second arguments))
    (define rate (get-third arguments))
    (define kind (if (= count 4) (get-item-at arguments 3) "low"))
    (if (not (and (is-integer order) (>= order 1) (<= order maximum-butter-order)))
        (fail "butter needs an order from 1 to 12, got" (format-math order)))
    (if (not (and (is-number rate) (> rate 0)))
        (fail "butter needs a positive sample rate in Hz, got" (format-math rate)))
    (if (not (and (is-number cutoff) (> cutoff 0) (< cutoff (/ rate 2))))
        (fail "butter needs a cutoff between 0 and rate/2 =" (format-math (/ rate 2)) "Hz, got" (format-math cutoff)))
    (if (not (or (= kind "low") (= kind "high")))
        (fail "butter makes \"low\" or \"high\" filters, got" (format-math kind)))
    (define angle (* cutoff (/ 1 rate)))
    (define warped (approximate-number (list '* (list 'sin (list '* 'π angle)) (list '^ (list 'cos (list '* 'π angle)) -1))))
    (define sections '())
    (define k 1)
    (while (<= (* 2 k) order)
      (define sine (approximate-number (list 'sin (list '* 'π (/ (- (* 2 k) 1) (* 2 order))))))
      (set sections (prepend (build-butter-section warped sine (= kind "high")) sections))
      (set k (+ k 1)))
    (if (= (- order (* 2 (floor (/ order 2)))) 1)
        (set sections (prepend (build-butter-section warped nothing (= kind "high")) sections)))
    (define b (fold-items (function (total section) (multiply-coefficient-lists total (first section))) '(1) sections))
    (define a (fold-items (function (total section) (multiply-coefficient-lists total (get-second section))) '(1) sections))
    (define lead (first a))
    (define round-all
      (function (items) (build-list (map-items (function (c) (approximate-formula (/ c lead) 15)) items))))
    (build-list (list (round-all b) (round-all a) rate))))
