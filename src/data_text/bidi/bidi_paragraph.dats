#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"

fn next_index{w,v:nat | w <= SZ_MAX}{f,i:nat | i < f; f <= w}(
    work: !BidiWorkAt(w, v),
    i: int(i),
    finish: int(f)
):<!wrt> [j:int | i < j; j <= f] int(j) =
    if not(bidi_class_is_isolate(bidi_original_at(work, i))) then
        i + 1
    else let
        val matching = bidi_match_at(work, i)
    in
        if matching < 0 then
            finish
        else if matching >= finish then
            finish
        else if matching <= i then
            i + 1
        else
            matching + 1
    end

fun strong_index{w,v:nat | w <= SZ_MAX}{f,i:nat | i <= f; f <= w} .<f-i>. (
    finish: int(f),
    work: !BidiWorkAt(w, v),
    i: int(i)
):<!wrt> [j:int | i <= j; j <= f] int(j) =
    if i >= finish then
        i
    else if bidi_class_is_strong(bidi_original_at(work, i)) then
        i
    else
        strong_index(finish, work, next_index(work, i, finish))

fn strong_level{w,v,f,s:nat | f <= w; w <= SZ_MAX}(
    work: !BidiWorkAt(w, v),
    start: int(s),
    finish: int(f),
    fallback: BidiBase
):<!wrt> BidiBase =
    if start >= finish then
        fallback
    else let
        val at = strong_index(finish, work, start)
    in
        if at >= finish then
            fallback
        else if bidi_class_is_ltr(bidi_original_at(work, at)) then
            0
        else
            1
    end

implement bidi_paragraph_level(work, direction) = let
    val n = bidi_count(work)
in
    case+ direction of
    | ForceLtr() => 0
    | ForceRtl() => 1
    | AutoLtr() => strong_level(work, 0, n, 0)
    | AutoRtl() => strong_level(work, 0, n, 1)
end

implement bidi_first_strong_level(work, start, finish) = let
    val n = bidi_count(work)
in
    strong_level(work, start, finish, 0)
end
