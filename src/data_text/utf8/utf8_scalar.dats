#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
#include "foundation/checked_ix.hats"

implement scalar_count(text) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    count
end

implement scalar_errors(text) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    errors
end

implement scalar_value_at(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    checked_nat("scalar_value_at", bufn_get32(values, index))
end

implement scalar_start_at(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    checked_nat("scalar_start_at", bufn_get32(starts, index))
end

implement scalar_end_at(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    checked_nat("scalar_end_at", bufn_get32(ends, index))
end

implement scalar_put_at(text, index, value, start, finish) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val () = bufn_set32(values, index, value)
    val () = bufn_set32(starts, index, start)
in
    bufn_set32(ends, index, finish)
end

(* The comparison with the static count is the whole check: the flag reports a miss. *)
implement scalar_value_opt(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val k = airlock_int(index)
in
    if k < 0 then
        @(false, 0)
    else if k >= count then
        @(false, 0)
    else
        @(true, bufn_get32(values, k))
end

implement scalar_start_opt(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val k = airlock_int(index)
in
    if k < 0 then
        @(false, 0)
    else if k >= count then
        @(false, 0)
    else
        @(true, bufn_get32(starts, k))
end

implement scalar_end_opt(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val k = airlock_int(index)
in
    if k < 0 then
        @(false, 0)
    else if k >= count then
        @(false, 0)
    else
        @(true, bufn_get32(ends, k))
end

implement scalar_value_is(text, index, want) = let
    val @(found, v) = scalar_value_opt(text, index)
in
    if found then ieq(v, want) else false
end

implement scalar_start_is(text, index, want) = let
    val @(found, v) = scalar_start_opt(text, index)
in
    if found then ieq(v, want) else false
end

implement scalar_end_is(text, index, want) = let
    val @(found, v) = scalar_end_opt(text, index)
in
    if found then ieq(v, want) else false
end

implement scalar_dispose(text) = let
    val+ ~ScalarText(values, starts, ends, count, errors) = text
    val () = bufn_free(values)
    and () = bufn_free(starts)
in
    bufn_free(ends)
end
