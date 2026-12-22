#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
#include "data_text/private/buf_slot.hats"

fun fill{t,k,s:nat | s + t <= k; k <= SZ_MAX}{n,i:nat | i + n <= t} .<n>. (
    n: int(n),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    original: !arrayptr(BidiClassByte, t),
    current: !arrayptr(BidiClassByte, t),
    i: int(i),
    start: int(s),
    size: int(t)
):<1> void =
    if n = 0 then
        ()
    else let
        val code = property_value_of(map, scalar_value_at(text, start + i))
        val kind = bidi_class_byte(bidi_class_of(code))
        val () = arrayptr_set_at_gint<BidiClassByte>(original, i, kind)
        val () = arrayptr_set_at_gint<BidiClassByte>(current, i, kind)
    in
        fill(n - 1, map, text, original, current, i + 1, start, size)
    end

(* n scalars from start on: the caller guarantees start + n <= the scalar count. *)
fn make_work{k,s,n:nat | s + n <= k}(
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    start: int(s),
    n: int(n)
):<1> BidiWorkOf(n) = let
    val count = scalar_count(text) (* its type states the count is a size *)
    val original = mem_array_make_elt<BidiClassByte>(i2sz(n), bidi_class_byte(BL()))
    val current = mem_array_make_elt<BidiClassByte>(i2sz(n), bidi_class_byte(BL()))
    val [c:int] levels = alloc(n)
    val none: PosOf(n) = ~1
    val matching = mem_array_make_elt<PosOf(n)>(i2sz(n), none)
    val () = fill(n, map, text, original, current, 0, start, n)
in
    BidiWork(original, current, levels, matching, n, start)
end

implement bidi_make(map, text) = make_work(map, text, 0, scalar_count(text))

implement bidi_make_span(map, text, start, finish) = make_work(map, text, start, finish - start)

implement bidi_count(work) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    n
end

implement bidi_original_at(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bidi_class_of(char2int1(arrayptr_get_at_gint<BidiClassByte>(original, i)))
end

implement bidi_current_at(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bidi_class_of(char2int1(arrayptr_get_at_gint<BidiClassByte>(current, i)))
end

implement bidi_set_class_at(work, i, kind) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    arrayptr_set_at_gint<BidiClassByte>(current, i, bidi_class_byte(kind))
end

implement bidi_level_at(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bufn_get(levels, i)
end

implement bidi_set_level_at(work, i, level) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bufn_set(levels, i, level)
end

(* The explicit levels are at most 125 (BidiDepth), so a raised one is below 128: a byte. The byte
   column does not carry that bound, so the store names the low byte it keeps. *)
implement bidi_raise_level_at(work, i, by) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bufn_set(levels, i, byte_nat(byte_of_int(bufn_get(levels, i) + by)))
end

implement bidi_match_at{n}{i}(work, i) = let
    val+ BidiWork(original, current, levels, matching, cnt, start) = work
in
    arrayptr_get_at_gint<PosOf(n)>(matching, i)
end

implement bidi_set_match_at{n}{l,r}(work, left, right) = let
    val+ BidiWork(original, current, levels, matching, cnt, start) = work
    val l: PosOf(n) = left
    val r: PosOf(n) = right
    val () = arrayptr_set_at_gint<PosOf(n)>(matching, left, r)
in
    arrayptr_set_at_gint<PosOf(n)>(matching, right, l)
end

implement bidi_dispose(work) = let
    val+ ~BidiWork(original, current, levels, matching, n, start) = work
    val () = mem_array_free<BidiClassByte>(original, i2sz(n))
    val () = mem_array_free<BidiClassByte>(current, i2sz(n))
    val () = bufn_free(levels)
in
    mem_array_free(matching, i2sz(n))
end

implement bidi_source_index(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    start + i
end
