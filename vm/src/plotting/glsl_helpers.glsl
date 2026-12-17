// Complex numbers are vec2(real, imaginary).
vec2 cmultiply(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 csquare(vec2 a) { return vec2(a.x * a.x - a.y * a.y, 2.0 * a.x * a.y); }
vec2 cdivide(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / dot(b, b); }
vec2 cexponential(vec2 a) { return exp(a.x) * vec2(cos(a.y), sin(a.y)); }
vec2 clogarithm(vec2 a) { return vec2(log(length(a)), atan(a.y, a.x)); }
vec2 csqrt(vec2 a) {
  float size = length(a);
  return vec2(sqrt(max(0.5 * (size + a.x), 0.0)), (a.y < 0.0 ? -1.0 : 1.0) * sqrt(max(0.5 * (size - a.x), 0.0)));
}
vec2 csine(vec2 a) { return vec2(sin(a.x) * cosh(a.y), cos(a.x) * sinh(a.y)); }
vec2 ccosine(vec2 a) { return vec2(cos(a.x) * cosh(a.y), -sin(a.x) * sinh(a.y)); }
vec2 cabsolute(vec2 a) { return vec2(length(a), 0.0); }
vec2 carctangent(vec2 a) {
  vec2 difference = clogarithm(vec2(1.0 + a.y, -a.x)) - clogarithm(vec2(1.0 - a.y, a.x));
  return 0.5 * vec2(-difference.y, difference.x);
}
vec2 cpower_integer(vec2 a, int exponent) {
  bool isNegative = exponent < 0;
  int remaining = isNegative ? -exponent : exponent;
  vec2 result = vec2(1.0, 0.0);
  for (int step = 0; step < 9; step++) {
    if (remaining == 0) break;
    if ((remaining & 1) == 1) result = cmultiply(result, a);
    a = csquare(a);
    remaining >>= 1;
  }
  return isNegative ? cdivide(vec2(1.0, 0.0), result) : result;
}
vec2 cpower(vec2 a, vec2 exponent) {
  if (a.x == 0.0 && a.y == 0.0) return vec2(0.0);
  return cexponential(cmultiply(exponent, clogarithm(a)));
}
