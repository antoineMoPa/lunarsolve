; Run with: lunarsolve --lisp app/examples/tour.lisp

; Numbers are exact fractions.
(print (+ 1/3 1/6))                 ; 1/2
(print (= (+ 0.1 0.2) 0.3))         ; true

; Functions
(define square (function (x) (* x x)))
(print (square 12))                 ; 144

; if + recursion
(define factorial
  (function (n)
    (if (<= n 1)
        1
        (* n (factorial (- n 1))))))
(print (factorial 20))              ; 2432902008176640000
(print (factorial 30))              ; 265252859812191058636308480000000, numbers have no size limit

; while + set: Newton's method for the square root of 2
(define guess 1)
(define step 0)
(while (< step 4)
  (set guess (/ (+ guess (/ 2 guess)) 2))
  (set step (+ step 1)))
(print guess)                       ; 665857/470832

; Functions are values, and they capture variables.
(define make-counter
  (function ()
    (define count 0)
    (function ()
      (set count (+ count 1))
      count)))
(define count-up (make-counter))
(count-up)
(print (count-up))                  ; 2

; Quoted code is a list: the algebra system will work on these.
(define formula '(/ 1 x))
(print (first formula) (rest formula)) ; / (1 x)
