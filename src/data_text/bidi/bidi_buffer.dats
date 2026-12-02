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

fun fill{a,b,t,k,s:nat | t <= a; t <= b; s + t <= k; k <= SZ_MAX}{n,i:nat | i + n <= t} .<n>. (
    n: int(n),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    original: !BufN(a),
    current: !BufN(b),
    i: int(i),
    start: int(s),
    size: int(t)
): void =
    if n = 0 then
        ()
    else let
        val kind = property_value(map, scalar_value_at(text, start + i))
        val () = bufn_set(original, i, kind)
        val () = bufn_set(current, i, kind)
    in
        fill(n - 1, map, text, original, current, i + 1, start, size)
    end

(* The text's value column holds 4 bytes per scalar in a buffer of at most SZ_MAX bytes, so its
   scalar count is a size: one capacity read gives the bound to the type. *)
fn text_size{k:nat}(text: !ScalarTextOf(k)): [k <= SZ_MAX] void = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val capacity = bufn_capacity(values) (* its type states 4 * k <= SZ_MAX *)
in
    ()
end

(* n scalars from start on: the caller guarantees start + n <= the scalar count. *)
fun make_work{k,s,n:nat | s + n <= k}(
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    start: int(s),
    n: int(n)
): BidiWorkOf(n) = let
    val () = text_size(text)
    val [a:int] original = alloc(n)
    val [b:int] current = alloc(n)
    val [c:int] levels = alloc(n)
    val none: PosOf(n) = ~1
    val matching = mem_array_make_elt<PosOf(n)>(i2sz(n), none)
    val () = fill(n, map, text, original, current, 0, start, n)
in
    BidiWork(original, current, levels, matching, n, start)
end

implement bidi_make(map, text) = make_work(map, text, 0, scalar_count(text))

implement bidi_make_span(map, text, start, finish) = make_work(map, text, start, finish - start)

implement bidi_make_range(map, text, start, finish) =
    if start < 0 then
        WorkRejected()
    else if finish < start then
        WorkRejected()
    else if finish > scalar_count(text) then
        WorkRejected()
    else
        WorkMade(make_work(map, text, start, finish - start))

implement bidi_count(work) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    n
end

implement bidi_original_at(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bidi_class_of(bufn_get(original, i))
end

implement bidi_current_at(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bidi_class_of(bufn_get(current, i))
end

implement bidi_set_class_at(work, i, kind) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    bufn_set(current, i, bidi_class_code(kind))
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
    val () = bufn_free(original)
    val () = bufn_free(current)
    val () = bufn_free(levels)
in
    mem_array_free(matching, i2sz(n))
end

implement bidi_source_index(work, i) = let
    val+ BidiWork(original, current, levels, matching, n, start) = work
in
    start + i
end
