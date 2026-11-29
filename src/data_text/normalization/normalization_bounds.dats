#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_bounds.sats"

implement normalization_count_sum(a, b) =
    if ilt(a, 0) orelse ilt(b, 0) orelse igt(a, isub(NORMALIZATION_EXPANDED_LIMIT, b)) then
        ~1
    else let
        val sum = airlock_int(iadd(a, b))
    in
        if sum >= 0 then (
            if sum <= NORMALIZATION_EXPANDED_LIMIT then
                sum
            else
                ~1
        ) else
            ~1
    end
