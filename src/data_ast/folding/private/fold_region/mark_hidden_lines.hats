#include "data_ast/folding/private/fold_region/fold_bounds.hats"

(* Mark the lines of [i, t): both ends are proven inside the table and a size,
   so every store is proven and the step i + 1 fits an int. *)
fun mark_up{c,i,t:nat | t <= c; i <= t; t <= SZ_MAX} .<t-i>. (
    hidden: !BufN(c),
    i: int(i),
    t: int(t)
): void =
    if i < t then let
        val () = bufn_set(hidden, i, 1)
    in
        mark_up(hidden, i + 1, t)
    end else
        ()

(* A range already proven inside the table. *)
fun mark_lines{c,l,f:nat | l <= f; f <= c; f <= SZ_MAX}(
    hidden: !BufN(c),
    l: int(l),
    f: int(f)
): void = mark_up(hidden, l, f)

(* Mark the lines of [line, finish). The two ends come from the table (data):
   plain branches prove 0 <= line and finish <= the capacity (and a size), so
   the stores are proven; true when the range was marked (an empty range is
   marked), false when it does not fit the table and nothing was written. *)
fun mark_hidden_lines{c:nat}{l,f:int}(hidden: !BufN(c), l: int(l), f: int(f)): bool = let
    val cap = bufn_capacity(hidden)
in
    if l < f then (
        if l >= 0 then (
            if f <= cap then (
                if f <= SZ_MAX_VALUE then let
                    val () = mark_lines(hidden, l, f)
                in
                    true
                end else
                    false
            ) else
                false
        ) else
            false
    ) else
        true
end
