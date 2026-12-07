#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"

fun member{nb,m:nat}{n,s:nat | s < n; m <= nb}(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    slot: int(s),
    glyph: int
): bool = let
    val c = ot_cov_cache_get(cache, slot)
    val result = ot_coverage_index_bound{nb,m}(b, c, glyph)
in
    result.found
end

(* The rows left to compare are the recursion measure: left rows, each one a slot of the cache. *)
(* Reads input[s-1-i], i < left, with i+left <= s and 4*s <= c. Slots 1..back of the back+look+1 rows. *)
fun backtrack
    {nb,m:nat}
    {left,i,s,c:nat}
    {n:nat | i + left <= s; 4 * s <= c; c <= SZ_MAX; i + left < n; m <= nb}
    .<left>.
(
    left: int(left),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    i: int(i)
): bool =
    if left = 0 then
        true
    else if not(member(b, cache, i + 1, bufn_get32(input, start - 1 - i))) then
        false
    else
        backtrack(left - 1, b, cache, input, start, i + 1)

(* Reads input[s+1+i], i < left, inside the c bytes: 4*(s+1+i+left) <= c. *)
fun lookahead
    {nb,m:nat}
    {left,i,s,c,sl:nat}
    {n:nat | 4 * (s + 1 + i + left) <= c; c <= SZ_MAX; sl + i + left <= n; n <= SZ_MAX; m <= nb}
    .<left>.
(
    left: int(left),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    slot: int(sl),
    i: int(i)
): bool =
    if left = 0 then
        true
    else if not(member(b, cache, slot + i, bufn_get32(input, start + 1 + i))) then
        false
    else
        lookahead(left - 1, b, cache, input, start, slot, i + 1)

(* The replacement glyph of the covered index: the output array lies inside the table's span (validated
   at the parse and typed in the bound subtable); a slot outside it is logged and a miss. The main
   coverage total and the output count are equal by the parse, which the type does not state. *)
fun output_of{nb,m,bb,ll,i:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, ll),
    index: int(i),
    glyph: int
): GsubSingleResult = let
    val miss: GsubSingleResult = @{matched = false, glyph = glyph}

    fun unbound(): GsubSingleResult = let
        val () = println!("event=reverse_match status=rejected reason=output_outside_table")
    in
        miss
    end
in
    if index >= info.count then
        unbound()
    else
        @{matched = true, glyph = ot_u16n(b, info.span, info.output + 2 * index)}
end

fun fitted{nb,m,c,k,s,bb,l,i:nat | s < k; 4 * k <= c; c <= SZ_MAX; m <= nb}(
    bt: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, l),
    cache: !OtCoverageCache(m, bb + l + 1, bb + l + 1),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    index: int(i),
    glyph: int
): GsubSingleResult = let
    val miss: GsubSingleResult = @{matched = false, glyph = glyph}
in
    if info.back > start then
        miss
    else if info.look >= count - start then
        miss
    else if backtrack(info.back, bt, cache, input, start, 0) then (
        if lookahead(info.look, bt, cache, input, start, info.back + 1, 0) then
            output_of{nb,m,bb,l,i}(bt, info, index, glyph)
        else
            miss
    ) else
        miss
end

(* count and start are parsed once against the column: a window that does not fit it is a no-match.
   A column of k words fits the 4 * k bytes it is read from: k is at most the quarter of a size. *)
fun matched{nb,m,c,bb,l:nat | m <= nb}{k,s:int}(
    b: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, l),
    cache: !OtCoverageCache(m, bb + l + 1, bb + l + 1),
    input: !BufN(c),
    count: int(k),
    start: int(s)
): GsubSingleResult = let
    val miss: GsubSingleResult = @{matched = false, glyph = 0}
in
    if count < 0 then
        miss
    else if start < 0 then
        miss
    else if start >= count then
        miss
    else if count > 268435455 then
        miss
    else if 4 * count <= bufn_capacity(input) then let
        val glyph = bufn_get32(input, start)
        val first = ot_coverage_index_bound_at{nb,m}(b, ot_cov_cache_get(cache, 0), glyph)
    in
        if first.found then
            fitted(b, info, cache, input, count, start, first.index, glyph)
        else
            @{matched = false, glyph = glyph}
    end else
        miss
end

implement gsub_reverse_match_bound{nb,m,c}(b, table, input, count, start) = let
    val+ GsubReverseAt(info, cache) = table
in
    matched(b, info, cache, input, airlock_int(count), airlock_int(start))
end

implement gsub_reverse_image_fits(b, m) = m <= bufn_capacity(b)

implement gsub_reverse_image_refused() =
    println!("event=reverse_match status=rejected reason=image_shorter_than_table")

fun image_log(): GsubSingleResult = let
    val () = gsub_reverse_image_refused()
in
    @{matched = false, glyph = 0}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun checked{nb,m,c:nat}(
    b: !BufN(nb),
    m: int(m),
    table: !GsubReverseOf(m),
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult =
    if gsub_reverse_image_fits(b, m) then
        gsub_reverse_match_bound{nb,m,c}(b, table, input, count, start)
    else
        image_log()

implement gsub_reverse_match_n(b, table, input, count, start) = let
    val+ GsubReverse(m, inner) = table
in
    checked(b, m, inner, input, count, start)
end

implement gsub_reverse_match(b, table, input, count, start) = let
    val () = buf_index_borrow(b)
    val r = gsub_reverse_match_n(b, table, input, count, start)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gsub_reverse_dispose_of(table) = let
    val+ ~GsubReverseAt(info, cache) = table
in
    ot_cov_cache_dispose(cache)
end

implement gsub_reverse_dispose(table) = let
    val+ ~GsubReverse(m, inner) = table
in
    gsub_reverse_dispose_of(inner)
end
