#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_bounds.sats"

(* The module's one gate for counts handed in plain: lifted once; the comparisons below are the
   whole check (airlock_int states nothing). *)
fn count_gate(x: int):<> [v:int] int(v) = airlock_int(x)

implement normalization_count_sum_of(a, b) =
    if a < 0 then
        ~1
    else if b < 0 then
        ~1
    else if a > NORMALIZATION_EXPANDED_LIMIT then
        ~1
    else if b > NORMALIZATION_EXPANDED_LIMIT - a then
        ~1
    else
        a + b

implement normalization_count_sum(a, b) = normalization_count_sum_of(count_gate(a), count_gate(b))

implement normalization_next_index(i, f) = f - ((f - i) - 1)
