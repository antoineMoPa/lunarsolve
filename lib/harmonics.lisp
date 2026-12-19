; Legendre polynomials and spherical harmonics, exact. theta is the angle from the z axis and phi
; the angle around it. The harmonics have the sign of physics books (Condon-Shortley).

(load "library.lisp")

; The formulas grow with the degree, and plots lose digits beyond this.
(define max-harmonic-degree 20)

(define check-degree
  (function (name degree)
    (if (not (and (is-number degree) (is-integer degree) (>= degree 0) (<= degree max-harmonic-degree)))
        (fail name "needs a degree from 0 to" (join-texts (format-value max-harmonic-degree) ", got") (format-math degree)))))

; The derivative of the Legendre polynomial, `order` times:
; the sum over k of (-1)^k (2l - 2k)! / (2^l k! (l - k)! (l - 2k - order)!) x^(l - 2k - order)
(define derive-legendre
  (function (degree order x)
    (define total 0)
    (define k 0)
    (while (>= (- degree (* 2 k) order) 0)
      (define power (- degree (* 2 k) order))
      (define weight
        (/ (* (if (is-integer (/ k 2)) 1 -1) (compute-factorial (- (* 2 degree) (* 2 k))))
           (* (raise-number 2 degree) (compute-factorial k) (compute-factorial (- degree k)) (compute-factorial power))))
      (set total (add total (if (= power 0) weight (multiply weight (raise x power)))))
      (set k (+ k 1)))
    total))

(document 'legendre "Functions" "legendre(l, x)" "The Legendre polynomial of degree l. They are orthogonal from -1 to 1."
  '(("l" "the degree, from 0 to 20") ("x" "a number or a formula"))
  "unknown x; legendre(3, x)")

(define math:legendre
  (function (l x)
    (check-degree "legendre" l)
    (derive-legendre l 0 x)))

(define check-harmonic
  (function (name l m)
    (check-degree name l)
    (if (not (and (is-number m) (is-integer m) (<= m l) (>= m (- 0 l))))
        (fail name "needs an order m from -l to l, got" (format-math m)))))

; The part that depends on theta, for an order from 0: the squares of the harmonic add up to 1.
(define build-harmonic-profile
  (function (l order theta)
    (define scale
      (math:sqrt (multiply (/ (* (+ (* 2 l) 1) (compute-factorial (- l order))) (* 4 (compute-factorial (+ l order))))
                           (raise 'π -1))))
    (multiply (multiply scale (if (= order 0) 1 (raise (math:sin theta) order)))
              (derive-legendre l order (math:cos theta)))))

(document 'spherical_harmonic "Functions" "spherical_harmonic(l, m, theta, phi)" "The complex wave Y of degree l and order m on a sphere, with the sign of physics books."
  '(("l" "the degree, from 0 to 20") ("m" "the order, from -l to l")
   ("theta" "the angle from the z axis") ("phi" "the angle around the z axis"))
  "unknown theta, phi; spherical_harmonic(2, 1, theta, phi)")

(define math:spherical_harmonic
  (function (l m theta phi)
    (check-harmonic "spherical_harmonic" l m)
    (define order (if (< m 0) (- 0 m) m))
    (define sign (if (and (> m 0) (not (is-integer (/ m 2)))) -1 1))
    (multiply (multiply sign (build-harmonic-profile l order theta))
              (math:exp (multiply (multiply m 'ⅈ) phi)))))

(document 'real_harmonic "Functions" "real_harmonic(l, m, theta, phi)" "The real wave of degree l and order m on a sphere, like the shapes of atomic orbitals."
  '(("l" "the degree, from 0 to 20. 0, 1, 2, 3 are the orbitals s, p, d, f") ("m" "the order, from -l to l. Below 0, sin(m*phi) replaces cos(m*phi)")
   ("theta" "the angle from the z axis") ("phi" "the angle around the z axis"))
  "unknown theta, phi; real_harmonic(2, 1, theta, phi)")

(define math:real_harmonic
  (function (l m theta phi)
    (check-harmonic "real_harmonic" l m)
    (define order (if (< m 0) (- 0 m) m))
    (define profile (build-harmonic-profile l order theta))
    (if (= m 0) profile
        (multiply (multiply (math:sqrt 2) profile)
                  ((if (> m 0) math:cos math:sin) (multiply order phi))))))
