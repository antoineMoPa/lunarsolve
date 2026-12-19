; Signal processing. The work happens in crates/kernels/src/signal/.
;
; Vectors and matrices are math lists of exact numbers. Complex results are written
; re + im*ⅈ. The FFT rounds to 1e-9. Images and sounds show up in the web page.

(load "library.lisp")

(document 'fft "Signal" "fft(vector)" "The discrete Fourier transform. Results round to 1e-9."
  '(("vector" "a list of numbers"))
  "fft([1, 2, 1, 2])")

(define math:fft (function (vector) (signal-fft (expect-math-list vector))))
(document 'ifft "Signal" "ifft(vector)" "The inverse of fft."
  '(("vector" "a list of numbers"))
  "ifft(fft([1, 2, 3]))")

(define math:ifft (function (vector) (signal-ifft (expect-math-list vector))))
(document 'fft2 "Signal" "fft2(matrix)" "The Fourier transform of a matrix, rows then columns."
  '(("matrix" "a matrix of numbers"))
  "fft2([[1, 2], [3, 4]])")

(define math:fft2 (function (matrix) (signal-fft2 (expect-math-list matrix))))
(document 'ifft2 "Signal" "ifft2(matrix)" "The inverse of fft2."
  '(("matrix" "a matrix of numbers"))
  "ifft2(fft2([[1, 2], [3, 4]]))")

(define math:ifft2 (function (matrix) (signal-ifft2 (expect-math-list matrix))))

(document 'convolve "Signal" "convolve(u, v)" "The convolution of two lists."
  '(("u" "a list of numbers")
   ("v" "a list of numbers"))
  "convolve([1, 2, 3], [1, 1])")

; The full convolution, as long as both lists together minus 1.
(define math:convolve
  (function (vector kernel)
    (signal-convolve (expect-math-list vector) (expect-math-list kernel))))

(document 'convolve2d "Signal" "convolve2d(matrix, kernel)" "The 2D convolution, the size of matrix. Blurs and edges of images."
  '(("matrix" "a matrix, like an image")
   ("kernel" "a small matrix, like blur_kernel(5)"))
  "convolve2d([[1, 2], [3, 4]], [[1, 1], [1, 1]])")

; As large as the matrix, the kernel centered, zeros outside.
(define math:convolve2d
  (function (matrix kernel)
    (signal-convolve2d (expect-math-list matrix) (expect-math-list kernel))))

(document 'filter "Signal" "filter(b, a, vector)" "Runs a filter: a[1]*y[n] = sum of b[k]*x[n-k] - sum of a[k]*y[n-k]. Also filter(f, vector) with f = [b, a, rate], like butter(...) makes."
  '(("b" "the coefficients on the input")
   ("a" "the coefficients on the output. a[1] is not 0")
   ("vector" "the input signal"))
  "filter([1], [1, -1/2], [1, 0, 0, 0])")

; a[0]*y[n] = b[0]*x[n] + b[1]*x[n-1] + ... - a[1]*y[n-1] - ..., like scipy lfilter.
(define math:filter
  (function (arguments)
    (define count (count-items arguments))
    (if (= count 2)
        (do
          (define designed (expect-math-list (first arguments)))
          (if (not (and (>= (count-items designed) 3) (is-call-to '[] (get-second designed))))
              (fail "filter(f, vector) needs f = [b, a, rate], like butter(2, 100, 8000) makes"))
          (set arguments (list (get-second designed) (get-third designed) (get-second arguments)))))
    (if (not (= (count-items arguments) 3))
        (fail "write filter(b, a, vector) or filter(f, vector), like filter([1], [1, -1/2], [1, 0, 0, 0])"))
    (signal-filter (expect-math-list (first arguments)) (expect-math-list (get-second arguments))
                   (expect-math-list (get-third arguments)))))

(define build-repeated-items
  (function (item count)
    (define items '())
    (while (> count 0)
      (set items (prepend item items))
      (set count (- count 1)))
    items))

(document 'moving_average "Signal" "moving_average(vector, n)" "The average of the last n items, at each item."
  '(("vector" "a list of numbers")
   ("n" "how many items to average, from 1"))
  "moving_average([1, 2, 3, 4], 2)")

; The mean of the last n numbers.
(define math:moving_average
  (function (vector n)
    (if (not (and (is-integer n) (> n 0)))
        (fail "moving_average expects a whole number above 0, got" (format-math n)))
    (signal-filter
      (build-list (build-repeated-items (/ 1 n) n))
      (build-list (list 1))
      (expect-math-list vector))))

(document 'blur_kernel "Signal" "blur_kernel(n)" "An n by n matrix of 1/n^2, for convolve2d."
  '(("n" "the size, from 1"))
  "blur_kernel(3)")

; n by n, every number 1/n^2.
(define math:blur_kernel
  (function (n)
    (if (not (and (is-integer n) (> n 0)))
        (fail "blur_kernel expects a whole number above 0, got" (format-math n)))
    (build-list
      (build-repeated-items
        (build-list (build-repeated-items (/ 1 (* n n)) n))
        n))))

(document 'sobel_x "Signal" "sobel_x" "The 3 by 3 matrix that finds vertical edges, for convolve2d."
  '()
  "sobel_x")

; For convolve2d: the change from left to right, and from top to bottom.
(define math:sobel_x '([] ([] 1 0 -1) ([] 2 0 -2) ([] 1 0 -1)))
(document 'sobel_y "Signal" "sobel_y" "The 3 by 3 matrix that finds horizontal edges, for convolve2d."
  '()
  "sobel_y")

(define math:sobel_y '([] ([] 1 2 1) ([] 0 0 0) ([] -1 -2 -1)))

(document 'load_image "Signal" "load_image(path)" "Reads an image as a gray matrix, 0 to 255. The longest side is at most 256. Not in the browser."
  '(("path" "a file, relative to where lunarsolve runs"))
  "")

; Paths are relative to the folder where lunarsolve runs.
; Gray from 0 to 255, at most 256 pixels on the longest side.
(define math:load_image (function (path) (signal-load-image path)))
(document 'load_image_rgb "Signal" "load_image_rgb(path)" "Reads an image as three matrices: red, green, blue. Not in the browser."
  '(("path" "a file, relative to where lunarsolve runs"))
  "")

; A list of 3 matrices: red, green, blue.
(define math:load_image_rgb (function (path) (signal-load-image-rgb path)))
(document 'load_sound "Signal" "load_sound(path)" "Reads a WAV file as [rate, samples], the first 65536 samples. Not in the browser."
  '(("path" "a WAV file, relative to where lunarsolve runs"))
  "")

; [sample rate, samples]: mono, from -1 to 1, the first 65536 samples.
(define math:load_sound (function (path) (signal-load-sound path)))

(document 'show_image "Signal" "show_image(matrix)" "Shows a matrix as a gray image, or three matrices [red, green, blue] as a color image, in the web page."
  '(("matrix" "levels from 0 (black) to 255 (white). For color: a list of 3 matrices of the same size, like load_image_rgb gives"))
  "show_image([[0, 255], [255, 0]])")

(define math:show_image
  (function (matrix)
    (define media (list 'image (expect-math-list matrix)))
    (signal-describe-media media)
    media))

(document 'play_sound "Signal" "play_sound(vector, rate)" "Plays the samples, in the web page."
  '(("vector" "the samples, from -1 to 1")
   ("rate" "samples per second, like 8000"))
  "play_sound([0, 1, 0, -1], 8000)")

(define math:play_sound
  (function (vector rate)
    (define media (list 'sound rate (expect-math-list vector)))
    (signal-describe-media media)
    media))
