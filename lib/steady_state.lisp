; The periodic steady state of G·x + C·x' + N(x) = B·u(t), by shooting: find the start x that one
; period brings back to itself. step-nonlinear-system runs the periods (crates/kernels, which also
; tells what a branch is). Nothing here knows circuits.

(define shooting-iterations 40)
(define shooting-halvings 12)
; Lisp reads floats to a billionth, so distances count in millionths.
(define millionths 1000000)

; The rows of C that remember something, scaled to 1: only C·x carries over from step to step.
(define build-memory-rows
  (function (c)
    (define weigh-row
      (function (row) (fold-items (function (total cell) (+ total (if (< cell 0) (- 0 cell) cell))) 0 row)))
    (map-items
      (function (row) (floats-divide (floats row) (weigh-row row)))
      (keep-items (function (row) (> (weigh-row row) 0)) c))))

; The largest change in what the system remembers, in millionths.
(define measure-memory-change
  (function (memory-rows change)
    (define scaled (floats-multiply change millionths))
    (fold-items
      (function (largest row)
        (define size (floats-sum (floats-multiply row scaled)))
        (set size (if (< size 0) (- 0 size) size))
        (if (> size largest) size largest))
      0 memory-rows)))

(define multiply-rows-by-floats
  (function (rows vector)
    (floats (map-items (function (row) (floats-sum (floats-multiply row vector))) rows))))

(define measure-largest-float
  (function (vector)
    (define high (floats-max vector))
    (define low (- 0 (floats-min vector)))
    (if (> high low) high low)))

; Tells whether a small change grows from period to period: applied 64 times, with the growth
; counted over the last 32. An oscillator leaves its balance this way.
(define is-unstable-map
  (function (slopes)
    (define change (gaussian-floats (count-items slopes) 1))
    (define growth 1)
    (define count 0)
    (while (< count 64)
      (set change (multiply-rows-by-floats slopes change))
      (define largest (measure-largest-float change))
      (if (= largest 0) (do (set growth 0) (set count 64))
          (do
            (set change (floats-divide change largest))
            (if (>= count 32) (set growth (* growth largest)))
            (set count (+ count 1)))))
    ; 10% per period.
    (> growth 21)))

; Newton's move of the start: (I - slopes)·move = end - start.
(define find-shooting-move
  (function (slopes start end)
    (define row-index -1)
    (define rows
      (map-items
        (function (row)
          (set row-index (+ row-index 1))
          ; A hair above 1, so a system that never forgets still gives a move, if a huge one.
          (floats-subtract
            (floats (map-items (function (column) (if (= column row-index) (+ 1 (/ 1 1000000000000)) 0)) (count-to (count-items slopes))))
            row))
        slopes))
    (solve-linear-system rows (floats-subtract end start))))

; inputs: one floats per column of B, sampled over one period from its start. switches: (D values)
; each, the values sampled the same way. Returns one floats per row of O, sampled the same way.
; nothing when there is no steady state, or an unstable one.
(define solve-periodic-nonlinear-system
  (function (g c b inputs period o branches switches)
    (define count (if (is-empty inputs) 1024 (floats-count (first inputs))))
    ; A step ends at its input, and the period's last step at the first input.
    (define shift-samples (function (input) (floats-join (floats-slice input 1 count) (floats-slice input 0 1))))
    (define shifted-inputs (map-items shift-samples inputs))
    (define options
      (list (list 'switches
                  (map-items (function (switch) (list (first switch) (shift-samples (get-second switch)))) switches))))
    (define run-one-period
      (function (start guess)
        (step-nonlinear-system g c b shifted-inputs (/ period count) (+ count 1) 1 o branches start guess options)))
    (define memory-rows (build-memory-rows c))
    (define zero (floats (map-items (function (row) 0) g)))
    (define start zero)
    (define run (run-one-period zero zero))
    (if (not (= run nothing))
        (do (set start (get-second run)) (set run (run-one-period start start))))
    (define iteration 0)
    (define found nothing)
    (while (and (= found nothing) (not (= run nothing)) (< iteration shooting-iterations))
      (define end (get-second run))
      (define missed (measure-memory-change memory-rows (floats-subtract end start)))
      (define reach (+ 1 (/ (measure-memory-change memory-rows start) millionths)))
      (define move (find-shooting-move (get-third run) start end))
      (if (or (< missed (* reach (/ 1 100000))) (< (measure-memory-change memory-rows move) reach))
          (set found run)
          (do
            ; The whole move, or a part of it that gets closer. Otherwise one more period.
            (define portion 1)
            (define next nothing)
            (define halvings 0)
            (while (and (= next nothing) (< halvings shooting-halvings))
              (define moved (floats-add start (floats-multiply move portion)))
              (define tried (run-one-period moved end))
              (if (and (not (= tried nothing))
                       (< (measure-memory-change memory-rows (floats-subtract (get-second tried) moved)) missed))
                  (do (set start moved) (set next tried)))
              (set portion (/ portion 2))
              (set halvings (+ halvings 1)))
            (if (= next nothing) (do (set start end) (set next (run-one-period end end))))
            (set run next)
            (set iteration (+ iteration 1)))))
    (if (or (= found nothing) (is-unstable-map (get-third found))) nothing
        ; The end of the period stands for its start.
        (map-items
          (function (output) (floats-join (floats-slice output count (+ count 1)) (floats-slice output 1 count)))
          (first found)))))
