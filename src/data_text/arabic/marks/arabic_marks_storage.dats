#include "data_text/arabic/marks/arabic_marks_internal.hats"

implement arabic_mark_unit(source, index) =
    @{
        scalar = scalar_value_at(source, index),
        start = scalar_start_at(source, index),
        finish = scalar_end_at(source, index)
    }

implement arabic_mark_store(source, index, unit) =
    scalar_put_at(source, index, unit.scalar, unit.start, unit.finish)

fun initialize{p,n,i:nat | 4 * (i + n) <= p} .<n>. (
    left: int(n),
    permutation: !BufN(p),
    index: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(permutation, index, index)
    in
        initialize(left - 1, permutation, index + 1)
    end

implement arabic_mark_initialize(permutation, count) = initialize(count, permutation, 0)
