; Signal processing. The work happens in vm/src/signal/.
;
; Vectors and matrices are math lists of exact numbers. Complex results are written
; re + im*ⅈ. The FFT rounds to 1e-9. Images and sounds show up in the web page.

(load "library.lisp")

(define math:fft (function (vector) (signal-fft (expect-math-list vector))))
(define math:ifft (function (vector) (signal-ifft (expect-math-list vector))))
(define math:fft2 (function (matrix) (signal-fft2 (expect-math-list matrix))))
(define math:ifft2 (function (matrix) (signal-ifft2 (expect-math-list matrix))))

; The full convolution, as long as both lists together minus 1.
(define math:convolve
  (function (vector kernel)
    (signal-convolve (expect-math-list vector) (expect-math-list kernel))))

; As large as the matrix, the kernel centered, zeros outside.
(define math:convolve2d
  (function (matrix kernel)
    (signal-convolve2d (expect-math-list matrix) (expect-math-list kernel))))

; a[0]*y[n] = b[0]*x[n] + b[1]*x[n-1] + ... - a[1]*y[n-1] - ..., like scipy lfilter.
(define math:filter
  (function (b a vector)
    (signal-filter (expect-math-list b) (expect-math-list a) (expect-math-list vector))))

(define build-repeated-items
  (function (item count)
    (define items '())
    (while (> count 0)
      (set items (prepend item items))
      (set count (- count 1)))
    items))

; The mean of the last n numbers.
(define math:moving_average
  (function (vector n)
    (if (not (and (is-integer n) (> n 0)))
        (fail "moving_average expects a whole number above 0, got" (format-math n)))
    (signal-filter
      (build-list (build-repeated-items (/ 1 n) n))
      (build-list (list 1))
      (expect-math-list vector))))

; n by n, every number 1/n^2.
(define math:blur_kernel
  (function (n)
    (if (not (and (is-integer n) (> n 0)))
        (fail "blur_kernel expects a whole number above 0, got" (format-math n)))
    (build-list
      (build-repeated-items
        (build-list (build-repeated-items (/ 1 (* n n)) n))
        n))))

; For convolve2d: the change from left to right, and from top to bottom.
(define math:sobel_x '([] ([] 1 0 -1) ([] 2 0 -2) ([] 1 0 -1)))
(define math:sobel_y '([] ([] 1 2 1) ([] 0 0 0) ([] -1 -2 -1)))

; Paths are relative to the folder where lunarsolve runs.
; Gray from 0 to 255, at most 256 pixels on the longest side.
(define math:load_image (function (path) (signal-load-image path)))
; A list of 3 matrices: red, green, blue.
(define math:load_image_rgb (function (path) (signal-load-image-rgb path)))
; [sample rate, samples]: mono, from -1 to 1, the first 65536 samples.
(define math:load_sound (function (path) (signal-load-sound path)))

(define math:show_image
  (function (matrix)
    (define media (list 'image (expect-math-list matrix)))
    (signal-describe-media media)
    media))

(define math:play_sound
  (function (vector rate)
    (define media (list 'sound rate (expect-math-list vector)))
    (signal-describe-media media)
    media))
