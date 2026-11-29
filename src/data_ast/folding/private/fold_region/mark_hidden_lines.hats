(* Mark the lines of [line, finish). The two ends come from the document (data):
   plain branches prove 0 <= line and finish <= the capacity, so the stores are
   proven; true when the range was marked (an empty range is marked), false when
   it does not fit the table and nothing was written. *)
fun mark_up{c,i,t:nat | t <= c; i <= t} .<t-i>. (hidden: !BufN(c), i: int(i), t: int(t)): void =
    if i < t then let
        val () = bufn_set(hidden, i, 1)
    in
        mark_up(hidden, i + 1, t)
    end else
        ()

fun mark_hidden_lines{c:nat}(hidden: !BufN(c), line: int, finish: int): bool = let
    val cap = bufn_capacity(hidden)
    val [l:int] l = airlock_int(line)
    val [f:int] f = airlock_int(finish)
in
    if l < f then (
        if l >= 0 then (
            if f <= cap then let
                val () = mark_up(hidden, l, f)
            in
                true
            end else
                false
        ) else
            false
    ) else
        true
end
