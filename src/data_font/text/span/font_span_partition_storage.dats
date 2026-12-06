#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "data_font/native/text/native_text_items_work.sats"
staload "mem.sats"
#include "mem_array.hats"

(* The cut table covers the scalars 0 .. L-1 (L <= c), written once by the marks.
   Every walk below carries its remaining length, so each read is a proven offset. *)
fun measure{n,i,c,t:nat | i + n <= c; c <= SZ_MAX; t + n <= SZ_MAX} .<n>. (
    left: int(n),
    cuts: !BufN(c),
    index: int(i),
    total: int(t)
): [r:nat | r <= t + n] int(r) =
    if left = 0 then
        total
    else if ine(bufn_get(cuts, index), 0) then
        measure(left - 1, cuts, index + 1, total + 1)
    else
        measure(left - 1, cuts, index + 1, total)

fun finish{n,i,c:nat | i + n <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    cuts: !BufN(c),
    index: int(i)
): [j:nat | i <= j; j <= i + n] int(j) =
    if left = 0 then
        index
    else if ine(bufn_get(cuts, index), 0) then
        index
    else
        finish(left - 1, cuts, index + 1)

(* Item row r starts at scalar s; the next cut lies in s+1 .. L, so the stop is past the start.
   A start that is not below the limit is a broken partition, reported as false. *)
fun fill{k,n,r,s,L,c:nat | s <= L; L <= c; c <= SZ_MAX; n <= SZ_MAX} .<k>. (
    left: int(k),
    a: !NativeTextAnalysis,
    cuts: !BufN(c),
    items: !NativeTextItemsOf(n),
    faces: !arrayptr(FontSpanCandidate, n),
    start: int(s),
    limit: int(L),
    row: int(r)
): bool =
    if left = 0 then
        true
    else if row >= native_text_items_count(items) then
        false
    else if start >= limit then
        false
    else let
        val stop = finish(limit - start - 1, cuts, start + 1)
        val @(read, item) = native_text_item_read(a, start, stop)
        val @(known, face) = font_span_candidate_of_code(bufn_get(cuts, start))
    in
        if not(read) then
            false
        else if not(known) then
            false
        else let
            val () = native_text_items_set(items, row, item)
            val () = arrayptr_set_at<FontSpanCandidate>(faces, i2sz(row), face)
        in
            fill(left - 1, a, cuts, items, faces, stop, limit, row + 1)
        end
    end

fun allocated{L,c,n:nat | L <= c; c <= SZ_MAX; 4 * L <= SZ_MAX; n <= L}(
    a: !NativeTextAnalysis,
    cuts: !BufN(c),
    limit: int(L),
    n: int(n)
): FontSpanItemsRead = let
    val empty: NativeTextItem = @{
        start = 0,
        finish = 0,
        sourceStart = 0,
        sourceEnd = 0,
        level = 0,
        script = @{code = SCRIPT_UNKNOWN}
    }
    val items = NativeTextItems(mem_array_make_elt<NativeTextItem>(i2sz(n), empty), n)
    val faces = mem_array_make_elt<FontSpanCandidate>(i2sz(n), SpanMissingCandidate())
in
    if fill(n, a, cuts, items, faces, 0, limit, 0) then
        FontSpanItemsAccepted(items, faces)
    else let
        val () = native_text_items_dispose(items)
        val () = mem_array_free(faces, i2sz(n))
    in
        FontSpanItemsRejected(ItemsAdvance())
    end
end

(* A table of at least n bytes (one spare byte for an empty analysis), zeroed by the allocator; its capacity is a size. *)
fun zeroed{n:nat}(n: int(n)): [c:nat | n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(n)

fun cut_table{n:nat | n <= SZ_MAX}(n: int(n)): [c:nat | n <= c; c <= SZ_MAX] BufN(c) = let
    val table = zeroed(n)
    val capacity = bufn_capacity(table)
in
    table
end

implement font_span_items_make(f, assets, a) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val size = scalar_count(text)
    val cuts = cut_table(size)
    val marked = font_span_partition_mark(f, assets, a, cuts)
in
    if marked then let
        val result = allocated(a, cuts, size, measure(size, cuts, 0, 0))
        val () = bufn_free(cuts)
    in
        result
    end else let
        val () = bufn_free(cuts)
    in
        FontSpanItemsRejected(ItemsAdvance())
    end
end
