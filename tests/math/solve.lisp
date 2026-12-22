; solve: polynomials, fractions, undoing functions, substitution, systems and matrices.
(group "solves polynomials exactly")
(math "unknown x, y, a, b, c")
(math "solve(2x + 3 == 7)" "[2]")
(math "solve(x^2 == 4)" "[-2, 2]")
(math "solve(x^2 - 5x + 6)" "[2, 3]")
(math "solve(x^2 + 1 == 0)" "[-i, i]")
(math "solve(x^3 == 8)" "[2, -1 + sqrt(3)*i, -1 - sqrt(3)*i]")
(math "solve(x^3 - 6x^2 + 11x - 6 == 0)" "[1, 2, 3]")
(math "solve(x^4 - 5x^2 + 4 == 0)" "[-2, -1, 1, 2]")
(math "solve((x - 1)^2*(x + 2) == 0)" "[-2, 1]")
(math "solve(a*x == 1, x)" "[1/a]")
(math "solve(y == x^3 + 2, x)[1]" "(y - 2)^(1/3)")

(group "finds numeric roots when no exact root exists")
(math "unknown x, y, a, b, c")
(math "solve(x^3 - 2x - 5 == 0)"
  "[2.094551482, -1.047275741 + 1.135939889*i, -1.047275741 - 1.135939889*i]")

(group "solves fractions and functions")
(math "unknown x, y, a, b, c")
(math "solve(1/x + 1/(x + 1) == 1)" "[-sqrt(5)/2 + 1/2, sqrt(5)/2 + 1/2]")
(math "solve(x/(x - 1) == 1/(x - 1))" "[]")
(math "solve(exp(2x) - 3exp(x) + 2 == 0)" "[0, ln(2)]")
(math "solve(x - 3sqrt(x) + 2 == 0)" "[1, 4]")
(math "solve(sqrt(x) == -1)" "[]")
(math "solve(sqrt(x + 1) == 3)" "[8]")
(math "solve(ln(x) == 2)" "[exp(2)]")
(math "solve(2^x == 8)" "[3]")
(math "solve(3^x == 1/9)" "[-2]")
(math "solve(abs(x - 1) == 3)" "[-2, 4]")

(group "solves systems and matrices")
(math "unknown x, y, a, b, c")
(math "solve([x + y == 3, x - y == 1], [x, y])" "[[x == 2, y == 1]]")
(math "solve([x^2 + y^2 == 25, y == x + 1])" "[[x == -4, y == -3], [x == 3, y == 4]]")
(math "solve([[1, 2], [3, 4]], [5, 6])" "[-4, 9/2]")

(group "solves two circles through the line where they meet")
(math "unknown x, y, z, a, r")
(math "solve([x^2 + y^2 == 4, (x - 1)^2 + (y - 2)^2 == 4], [x, y])"
  "[[x == sqrt(55)/5 + 1/2, y == -sqrt(55)/10 + 1], [x == -sqrt(55)/5 + 1/2, y == sqrt(55)/10 + 1]]")
(math "solve([2x^2 + 2y^2 == 8, 3(x - 1)^2 + 3(y - 1)^2 == 12], [x, y])"
  "[[x == sqrt(7)/2 + 1/2, y == -sqrt(7)/2 + 1/2], [x == -sqrt(7)/2 + 1/2, y == sqrt(7)/2 + 1/2]]")
(math "solve([x^2 + y^2 == 1, (x - 2)^2 + y^2 == 1], [x, y])" "[[x == 1, y == 0]]")
(math "solve([x^2 + y^2 == 1, x^2 + y^2 == 4], [x, y])" "[]")
(math "solve([x^2 + y^2 == r^2, (x - a)^2 + y^2 == r^2], [x, y])"
  "[[x == a/2, y == -sqrt(-a^2/4 + r^2)], [x == a/2, y == sqrt(-a^2/4 + r^2)]]")
(math "solve([x^2 + y^2 + z^2 == 3, (x - 1)^2 + y^2 + z^2 == 2, x^2 + (y - 1)^2 + z^2 == 2], [x, y, z])"
  "[[x == 1, y == 1, z == -1], [x == 1, y == 1, z == 1]]")

(group "explains what it cannot solve")
(math "unknown x, y, a, b, c")
(math "solve(sin(x) == 0)" "solve cannot isolate x in sin(x) == 0")
(math "solve(x == x)" "every value solves this equation")
(math "solve(a*x == 1)"
  "name the unknown to solve for, like solve(a*x == 1, x). This equation has [a, x]")

(group "shows roots in LaTeX")
(math "unknown x")
(latex "solve(x^2 == 2)" "\\left[-\\sqrt{2},\\; \\sqrt{2}\\right]")
(math "solve(x < 1)" "(-infinity, 1)")

(group "keeps vanishing linear pivots in systems")
(math "unknown r, a, x, y")
(math "solve([(r-1)*(a-2) == 0, a*(r-2) == 0], [r,a])" "[[r == 1, a == 0], [r == 2, a == 2]]")
(math "solve([x*y == 0, x+y == 1], [x,y])" "[[x == 0, y == 1], [x == 1, y == 0]]")
(math "solve([x*y == 1, y == 0], [x,y])" "[]")
(math "solve([x*y == 0, y == 0], [x,y])" "[[y == 0]]")
