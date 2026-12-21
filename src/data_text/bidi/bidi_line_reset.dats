#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_line.sats"

(* L1 walks the line backwards: InTail while only whitespace and isolate formatting characters
   have been seen since the line end or a segment / paragraph separator, AfterTail once another
   character was seen. *)
datatype LineTail =
    | InTail
    | AfterTail

(* The level is reset at a separator, and at whitespace only inside the tail. *)
fn reset_space{w:nat}{i:nat | i < w}(
    work: !BidiWorkOf(w),
    i: int(i),
    base: BidiBase,
    tail: LineTail
):<!wrt> void =
    case+ tail of
    | InTail() => bidi_set_level_at(work, i, base)
    | AfterTail() => ()

fn reset_one{w:nat}{i:nat | i < w}(
    work: !BidiWorkOf(w),
    i: int(i),
    base: BidiBase,
    tail: LineTail
):<!wrt> LineTail = let
    val kind = bidi_original_at(work, i)
in
    if bidi_class_is_removed(kind) then
        tail
    else if bidi_is_line_separator(kind) then let
        val () = bidi_set_level_at(work, i, base)
    in
        InTail()
    end else if not(bidi_is_line_space(kind)) then
        AfterTail()
    else let
        val () = reset_space(work, i, base, tail)
    in
        tail
    end
end

(* Positions i-1 down to 0 remain: the count i is the metric. *)
fun reset{w:nat}{i:nat | i <= w} .<i>. (
    i: int(i),
    work: !BidiWorkOf(w),
    base: BidiBase,
    tail: LineTail
):<!wrt> void =
    if i = 0 then
        ()
    else let
        val next = reset_one(work, i - 1, base, tail)
    in
        reset(i - 1, work, base, next)
    end

implement bidi_line_reset(work, finish, base) = reset(finish, work, base, InTail())
