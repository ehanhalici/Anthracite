#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_line.sats"

fun reset_one{w:nat}{i:nat | i < w}(
    work: !BidiWorkOf(w),
    i: int(i),
    base: int,
    trailing: bool
): bool = let
    val kind = bidi_original_at(work, i)
in
    if bidi_class_is_removed(kind) then
        trailing
    else if bidi_is_line_separator(kind) then let
        val () = bidi_set_level_at(work, i, base)
    in
        true
    end else if not(bidi_is_line_space(kind)) then
        false
    else let
        val () =
            if trailing then
                bidi_set_level_at(work, i, base)
            else
                ()
    in
        trailing
    end
end

(* Positions i-1 down to 0 remain: the count i is the metric. *)
fun reset{w:nat}{i:nat | i <= w} .<i>. (
    i: int(i),
    work: !BidiWorkOf(w),
    base: int,
    trailing: bool
): void =
    if i = 0 then
        ()
    else let
        val next = reset_one(work, i - 1, base, trailing)
    in
        reset(i - 1, work, base, next)
    end

implement bidi_line_reset(work, finish, base) = reset(finish, work, base, true)
