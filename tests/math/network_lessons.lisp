; The trainer of the lessons in webui/src/samples/network_samples.ts: plain math, with no train_network.
(group "a trainer in plain math")
(math "unknown x
answer(w, x) = sum([w[8 + j]*tanh(w[j]*x + w[4 + j]) for j in 1..4]) + w[13]
inputs = [k/2 for k in -6..6]
find_misses(w) = [approx(answer(w, t) - sin(t)) for t in inputs]
measure_error(misses) = approx(dot(misses, misses)/13)
function find_slopes(w, x)
  h = [approx(tanh(w[j]*x + w[4 + j])) for j in 1..4]
  s = [w[8 + j]*(1 - h[j]^2) for j in 1..4]
  return approx([x*s[1], x*s[2], x*s[3], x*s[4], s[1], s[2], s[3], s[4], h[1], h[2], h[3], h[4], 1])
end
w = [1, -1, 0.5, 1.5, 0.5, 1, -0.5, -1, 0.1, 0.1, 0.1, 0.1, 0.1]
damping = 1
for k in 1..25
  misses = find_misses(w)
  J = [find_slopes(w, t) for t in inputs]
  next = approx(w - solve(approx(transpose(J)*J) + damping*identity(13), approx(transpose(J)*misses)))
  if measure_error(find_misses(next)) < measure_error(misses)
    w = next
    damping = damping/4
  else
    damping = damping*4
  end
end
network_error(answer(w, x), sin(x), [x], [[-3, 3]])[1] < 1/100" "true")
