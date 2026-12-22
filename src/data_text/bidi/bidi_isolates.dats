#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "data_text/bidi/bidi_column.hats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"

(* d open isolates are on the stack at scalar i, so d <= i: every push is a free slot. *)
fn match_one{w,v:nat | w <= SZ_MAX}{i:nat | i < w}{d:nat | d <= i}(
    work: !BidiWorkAt(w, v),
    stack: !arrayptr(Ix(w), w),
    depth: int(d),
    i: int(i)
):<!wrt> [e:nat | e <= i + 1] int(e) = let
    val kind = bidi_original_at(work, i)
in
    if bidi_class_is_isolate(kind) then let
        val () = arrayptr_set_at_gint<Ix(w)>(stack, depth, i)
    in
        depth + 1
    end else if not(bidi_class_is_pdi(kind)) then
        depth
    else if depth = 0 then
        depth
    else let
        val opening = arrayptr_get_at_gint<Ix(w)>(stack, depth - 1)
        val () = bidi_set_match_at(work, opening, i)
    in
        depth - 1
    end
end

fun match_all{w,v:nat | w <= SZ_MAX}{m,i:nat | i + m <= w}{d:nat | d <= i} .<m>. (
    m: int(m),
    work: !BidiWorkAt(w, v),
    stack: !arrayptr(Ix(w), w),
    depth: int(d),
    i: int(i)
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val next = match_one(work, stack, depth, i)
    in
        match_all(m - 1, work, stack, next, i + 1)
    end

implement bidi_match_isolates(work) = let
    val n = bidi_count(work)
    val stack = bidi_ix_column(n)
    val () = match_all(n, work, stack, 0, 0)
in
    mem_array_free(stack, i2sz(n))
end
