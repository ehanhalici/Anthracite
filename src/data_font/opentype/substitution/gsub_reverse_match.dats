#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

(* Reads input[s-1-i], i < n, with i+n <= s and 4*s <= c. *)
(* Slots 1..back of the back+look+1 rows. *)
fun backtrack
    {nb,m:nat}
    {fuel,i,s,c:nat}
    {n:nat | i + fuel <= s; 4 * s <= c; i + fuel < n; m <= nb}
    .<fuel>.
(
    fuel: int(fuel),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    i: int(i)
): bool =
    if fuel = 0 then
        true
    else if not(member(b, cache, i + 1, bufn_get32(input, start - 1 - i))) then
        false
    else
        backtrack(fuel - 1, b, cache, input, start, i + 1)

(* Reads input[s+1+i], i < n, inside the c bytes: 4*(s+1+i+n) <= c. *)
fun lookahead
    {nb,m:nat}
    {fuel,i,s,c,sl:nat}
    {n:nat | 4 * (s + 1 + i + fuel) <= c; sl + i + fuel <= n; m <= nb}
    .<fuel>.
(
    fuel: int(fuel),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    slot: int(sl),
    i: int(i)
): bool =
    if fuel = 0 then
        true
    else if not(member(b, cache, slot + i, bufn_get32(input, start + 1 + i))) then
        false
    else
        lookahead(fuel - 1, b, cache, input, start, slot, i + 1)

(* The replacement glyph of the covered index: the output array lies inside the table's span (validated
   at the parse and typed in the bound subtable); a slot outside it is logged and a miss. *)
fun output_of{nb,m,bb,ll:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, ll),
    index: int,
    glyph: int
): GsubSingleResult = let
    val i = airlock_int(index)
    val miss: GsubSingleResult = @{matched = false, glyph = glyph}

    fun unbound(): GsubSingleResult = let
        val () = println!("event=reverse_match status=rejected reason=output_outside_table")
    in
        miss
    end
in
    if i < 0 then
        unbound()
    else if i >= info.count then
        unbound()
    else
        @{matched = true, glyph = ot_u16n(b, info.span, info.output + 2 * i)}
end

fun fitted{nb,m,c,k,s,bb,l:nat | s < k; 4 * k <= c; m <= nb}(
    bt: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, l),
    cache: !OtCoverageCache(m, bb + l + 1, bb + l + 1),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    index: int,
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
            output_of(bt, info, index, glyph)
        else
            miss
    ) else
        miss
end

(* count and start are parsed once against the column: a window that does not fit it is a no-match. *)
fun matched{nb,m,c,bb,l:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, l),
    cache: !OtCoverageCache(m, bb + l + 1, bb + l + 1),
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult = let
    val k = airlock_int(count)
    and s = airlock_int(start)
    val miss: GsubSingleResult = @{matched = false, glyph = 0}
in
    if k < 0 then
        miss
    else if s < 0 then
        miss
    else if s >= k then
        miss
    else if 4 * k <= bufn_capacity(input) then let
        val glyph = bufn_get32(input, s)
        val first = ot_coverage_index_bound{nb,m}(b, ot_cov_cache_get(cache, 0), glyph)
    in
        if first.found then
            fitted(b, info, cache, input, k, s, first.index, glyph)
        else
            @{matched = false, glyph = glyph}
    end else
        miss
end

fun image_log(): GsubSingleResult = let
    val () = println!("event=reverse_match status=rejected reason=image_shorter_than_table")
in
    @{matched = false, glyph = 0}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun checked{nb,m,c,bb,l:nat}(
    b: !BufN(nb),
    info: GsubReverseInfoOf(m, bb, l),
    cache: !OtCoverageCache(m, bb + l + 1, bb + l + 1),
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult =
    if info.image <= bufn_capacity(b) then
        matched{nb,m,c,bb,l}(b, info, cache, input, count, start)
    else
        image_log()

implement gsub_reverse_match_n(b, table, input, count, start) = let
    val+ GsubReverse(info, cache) = table
in
    checked(b, info, cache, input, count, start)
end

implement gsub_reverse_match(b, table, input, count, start) = let
    val () = buf_index_borrow(b)
    val r = gsub_reverse_match_n(b, table, input, count, start)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gsub_reverse_dispose(table) = let
    val+ ~GsubReverse(info, cache) = table
in
    ot_cov_cache_dispose(cache)
end
