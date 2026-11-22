(* Mark the lines of [line, finish) that the table holds: the range is
   intersected with [0, capacity), so every store is proven (static bounds)
   and a line outside the table is not marked (it does not exist). *)
fun mark_up{c,i,t:nat | t <= c; i <= t} .<t-i>. (
  hidden: !BufN(c), i: int(i), t: int(t)
): void =
  if i < t then let
    val () = bufn_set(hidden, i, 1)
  in mark_up(hidden, i + 1, t) end else ()

fun clamp_low(x: int): [s:nat] int(s) = let
  val [i:int] i = airlock_int(x)
in if i < 0 then 0 else i end

fun clamp_cap{c:nat}(x: int, cap: int(c)): [e:nat | e <= c] int(e) = let
  val [i:int] i = airlock_int(x)
in if i < 0 then 0 else (if i < cap then i else cap) end

fun mark_hidden_lines {c:nat}(hidden: !BufN(c), line: int, finish: int): void = let
  val start = clamp_low(line)
  val stop = clamp_cap(finish, bufn_capacity(hidden))
in
  if start < stop then mark_up(hidden, start, stop) else ()
end
