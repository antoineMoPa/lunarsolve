// Every sample runs alone: it declares its own unknowns and functions.

export interface Sample {
  group: string;
  title: string;
  source: string;
}

const RING_IMAGE = `function draw_ring(n)
  rows = []
  for i in 1..n
    row = []
    for j in 1..n
      d = (i - n/2)^2 + (j - n/2)^2
      if d > (n/4)^2 and d < (n/3)^2
        row = append(row, 255)
      else
        row = append(row, 0)
      end
    end
    rows = append(rows, row)
  end
  return rows
end
ring = draw_ring(48)`;

const SQUARE_WAVE = `function make_square_wave(count, half_period)
  wave = []
  for k in 0..count - 1
    if mod(floor(k/half_period), 2) == 0
      wave = append(wave, 1/2)
    else
      wave = append(wave, -1/2)
    end
  end
  return wave
end`;

export const SAMPLES: Sample[] = [
  { group: "Basics", title: "Exact fractions", source: "1/3 + 1/6" },
  { group: "Basics", title: "Square root", source: "sqrt(8)" },
  { group: "Basics", title: "Expand a power", source: "unknown x\nexpand((x + 1)^3)" },
  { group: "Basics", title: "Your own function", source: "f(n) = n^2 + 1\nf(5)" },
  {
    group: "Basics", title: "Loop and condition",
    source: `function sum_even(n)
  total = 0
  for k in 1..n
    if floor(k/2) == k/2
      total = total + k
    end
  end
  return total
end
sum_even(10)`,
  },

  { group: "Calculus", title: "Derivative", source: "unknown x\nderive(sin(x)/x)" },
  { group: "Calculus", title: "Integral", source: "unknown x\nintegrate(x*exp(x))" },
  { group: "Calculus", title: "Partial derivative", source: "unknown x, y\nderive(x^2*y, y)" },

  { group: "Plots", title: "Two curves", source: "unknown x\nplot(sin(x), x/3)" },
  { group: "Plots", title: "Circle", source: "unknown x, y\nplot(x^2 + y^2 == 4)" },
  { group: "Plots", title: "Surface", source: "unknown x, y\nplot(x*y^2)" },
  { group: "Plots", title: "Sphere", source: "unknown x, y, z\nplot(x^2 + y^2 + z^2 == 4)" },

  { group: "Fractals (GPU)", title: "Mandelbrot set", source: "unknown z, c\nfractal(z^2 + c)" },
  { group: "Fractals (GPU)", title: "Julia set", source: "unknown z, c\nfractal(z^2 + (-4/5 + 39/250*i), 300)" },
  { group: "Fractals (GPU)", title: "Julia set, spirals", source: "unknown z, c\nfractal(z^2 + (-7/10 + 27/100*i), 300)" },
  { group: "Fractals (GPU)", title: "Julia dendrite", source: "unknown z, c\nfractal(z^2 + i, 200)" },
  { group: "Fractals (GPU)", title: "Multibrot, power 3", source: "unknown z, c\nfractal(z^3 + c)" },
  { group: "Fractals (GPU)", title: "Multibrot, power 4", source: "unknown z, c\nfractal(z^4 + c)" },
  { group: "Fractals (GPU)", title: "Domain coloring: rational", source: "unknown z\nplot_complex((z^2 - 1)/(z^2 + z + 1), -3, 3)" },
  { group: "Fractals (GPU)", title: "Domain coloring: sin", source: "unknown z\nplot_complex(sin(z), -4, 4)" },
  { group: "Fractals (GPU)", title: "Domain coloring: essential singularity", source: "unknown z\nplot_complex(exp(1/z), -1, 1)" },

  { group: "Complex numbers", title: "Product", source: "(1 + 2i)*(3 - i)" },
  { group: "Complex numbers", title: "Inverse", source: "1/(1 + i)" },
  { group: "Complex numbers", title: "Root of -4", source: "sqrt(-4)" },
  { group: "Complex numbers", title: "Euler's identity", source: "exp(i*pi)" },
  { group: "Complex numbers", title: "Parts of 3 + 4i", source: "[re(3 + 4i), im(3 + 4i), conj(3 + 4i), arg(3 + 4i)]" },
  { group: "Complex numbers", title: "Modulus", source: "abs(3 + 4i)" },

  { group: "Integers", title: "Greatest common divisor", source: "gcd(12, 18, 30)" },
  { group: "Integers", title: "Factor 2^64 + 1", source: "factor(2^64 + 1)" },
  { group: "Integers", title: "Mersenne prime test", source: "is_prime(2^61 - 1)" },
  { group: "Integers", title: "Primes up to 100", source: "primes(100)" },
  { group: "Integers", title: "Bézout coefficients", source: "bezout(240, 46)" },
  { group: "Integers", title: "Modular power", source: "power_mod(4, 13, 497)" },
  { group: "Integers", title: "Factorial", source: "factorial(50)" },
  { group: "Integers", title: "Fibonacci", source: "fibonacci(100)" },
  { group: "Integers", title: "Binomial", source: "binomial(10, 3)" },

  { group: "Matrices", title: "Product", source: "m = [[1, 2], [3, 4]]\nm*m" },
  { group: "Matrices", title: "Determinant", source: "det([[1, 2], [3, 4]])" },
  { group: "Matrices", title: "Inverse", source: "inverse([[1, 2], [3, 4]])" },
  { group: "Matrices", title: "Solve a system", source: "solve([[1, 2], [3, 4]], [5, 6])" },
  { group: "Matrices", title: "Symbolic determinant", source: "unknown a, b, c, d\ndet([[a, b], [c, d]])" },
  { group: "Matrices", title: "Fibonacci by matrix power", source: "[[1, 1], [1, 0]]^10" },
  { group: "Matrices", title: "Cross product", source: "cross([1, 0, 0], [0, 1, 0])" },

  { group: "Signal processing", title: "FFT", source: "fft([1, 2, 3, 4])" },
  { group: "Signal processing", title: "FFT and back", source: "ifft(fft([1, 2, 3, 4]))" },
  { group: "Signal processing", title: "Convolution", source: "convolve([1, 2, 3], [1, 1])" },
  { group: "Signal processing", title: "Moving average", source: "moving_average([1, 2, 3, 4], 2)" },
  { group: "Signal processing", title: "Recursive filter", source: "filter([1], [1, -1/2], [1, 0, 0, 0])" },
  { group: "Signal processing", title: "Image: a ring", source: `${RING_IMAGE}\nshow_image(ring)` },
  { group: "Signal processing", title: "Image: blurred ring", source: `${RING_IMAGE}\nshow_image(convolve2d(ring, blur_kernel(5)))` },
  { group: "Signal processing", title: "Image: edges of a ring", source: `${RING_IMAGE}\nshow_image(convolve2d(ring, sobel_x))` },
  { group: "Signal processing", title: "Sound: square wave", source: `${SQUARE_WAVE}\nplay_sound(make_square_wave(4000, 9), 8000)` },

  { group: "Neural networks", title: "Activation functions", source: "unknown x\nplot(gelu(x), relu(x), sigmoid(x), -4, 4)" },
  { group: "Neural networks", title: "Derivative of sigmoid", source: "unknown x\nderive(sigmoid(x))" },
  { group: "Neural networks", title: "Softmax", source: "softmax([1, 2, 3])" },
  { group: "Neural networks", title: "A tiny layer", source: "W = [[1, -1], [2, 1/2]]\nrelu(W*[1, 2])" },

  { group: "Decimals", title: "Square root of 2", source: "approx(sqrt(2))" },
  { group: "Decimals", title: "Pi to 30 digits", source: "approx(pi, 30)" },
  { group: "Decimals", title: "A complex exponential", source: "approx(exp(i*pi/3))" },
  { group: "Decimals", title: "Numbers inside a formula", source: "unknown x\napprox(sqrt(2)*x + sigmoid(1))" },
  { group: "Decimals", title: "A spectrum", source: "approx(fft([1, 2, 3]))" },

  { group: "Memory", title: "Forget everything", source: "a = 5\nclear\na" },
];
