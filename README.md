# lunarsolve

A small language for exact math and algebra.

## Install

You need [Rust](https://rustup.rs) and [Node](https://nodejs.org) 22.18 or later. From this folder:

```
cargo install --path vm
```

## Use

```
lunarsolve              # start the prompt
lunarsolve file.math    # run a file
lunarsolve --web        # open the notebook with plots, at http://localhost:4747
```

## Language

```julia
# Exact numbers
1/3 + 1/6                  # 1/2
sqrt(8)                    # 2*sqrt(2)
sin(pi/6) + ln(e^2)        # 5/2

# Algebra
unknown x, y
x + x + 3                  # 2*x + 3
2x * 3x**2                 # 6*x^3
(x^2 - 1)/(x - 1)          # x + 1
expand((x + 1)^2)          # x^2 + 2*x + 1

# Complex numbers (i is the imaginary unit)
(1 + 2i)*(3 - i)           # 5 + 5*i
1/(1 + i)                  # 1/2 - i/2
sqrt(-4)                   # 2*i
exp(i*pi)                  # -1
abs(3 + 4i)                # 5, also re im conj arg

# Calculus
derive(1/x)                # -1/x^2
derive(x^2*y, y)           # x^2
integrate(x*exp(x))        # x*exp(x) - exp(x)

# Plots, in lunarsolve --web
plot([sin(x), x/3])
plot(sin(pi*x), -2, 2)     # from -2 to 2
plot(x^2 + y^2 == 4)       # a circle
plot(x*y)                  # a surface, z = x*y
unknown z
plot(x^2 + y^2 + z^2 == 4) # a sphere
unknown z, c
plot_complex((z^2 - 1)/(z^2 + z + 1))   # domain coloring, drawn by the GPU
fractal(z^2 + c)                        # the Mandelbrot set
fractal(z^2 + (-4/5 + 39/250*i), 300)   # a Julia set, 300 iterations

# Functions
f(n) = n^2 + 1
f(5)                       # 26
derive(f(x))               # 2*x

# Loops and conditions
function sum_even(n)
  total = 0
  for k in 1..n
    if floor(k/2) == k/2
      total = total + k
    end
  end
  return total
end
sum_even(10)               # 30

# Lists
list = [1, x, 3]
list[2]                    # x
length(list)               # 3
```

In the prompt, `help` shows more, and `save("play.math")` writes your session to a file.

## Change the web page

The page lives in `webui/`. `cargo build` bundles it into the program.

```
cd webui
npm test                 # types and unit tests
npm run test:browser     # the page in Chrome, against lunarsolve --web
```

## License

MIT
