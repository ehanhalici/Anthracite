(* left = finish - line lines remain; each step marks one. *)
fun mark_hidden_lines_left {c:nat}{k:nat} .<k>. (
  left: int(k), hidden: !BufN(c), line: int
): void =
  if left = 0 then ()
  else let
    val () = bufn_set(hidden, airlock_below(line, bufn_capacity(hidden)), 1)
  in
    mark_hidden_lines_left(left - 1, hidden, iadd(line, 1))
  end

fun mark_hidden_lines {c:nat}(hidden: !BufN(c), line: int, finish: int): void =
  mark_hidden_lines_left(airlock_nat(imax(0, isub(finish, line))), hidden, line)
