(* Mark the lines of [line, finish). The two ends come from the document (data),
   so each is checked once against the capacity (airlock_below stops the process
   on a line the table does not hold); the stores between are proven. *)
fun mark_up{c,i,t:nat | t <= c; i <= t} .<t-i>. (
  hidden: !BufN(c), i: int(i), t: int(t)
): void =
  if i < t then let
    val () = bufn_set(hidden, i, 1)
  in mark_up(hidden, i + 1, t) end else ()

fun mark_hidden_lines {c:nat}(hidden: !BufN(c), line: int, finish: int): void = let
  val cap = bufn_capacity(hidden)
  val [l:int] l = airlock_int(line)
  val [f:int] f = airlock_int(finish)
in
  if l < f then let
    val first = airlock_below(l, cap)
    val last = airlock_below(f - 1, cap)
  in
    if first <= last then mark_up(hidden, first, last + 1) else ()
  end else ()
end
