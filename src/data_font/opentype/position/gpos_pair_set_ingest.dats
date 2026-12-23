#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_sets.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fn reject{im,n,m,j:nat | j <= m}{w:int}(
    info: GposPairInfoOf(im, n),
    sets: GposPairSets(n, n),
    table: GposPairTable(im, n, m, w),
    cache: OtValueCache(m, j)
):<1> GposPairBoundRead(im) = let
    val () = gpos_pair_sets_dispose(sets)
    and () = gpos_pair_table_dispose(table)
    and () = ot_value_cache_dispose(cache)
in
    PairBoundRejected(ot_error(OtReference(), info.span))
end

fn complete{im,n,m,j:nat | j <= m; m <= SZ_MAX}{w:int}(
    info: GposPairInfoOf(im, n),
    sets: GposPairSets(n, n),
    table: GposPairTable(im, n, m, w),
    cache: OtValueCache(m, j)
):<1> GposPairBoundRead(im) =
    if ot_value_cache_filled(cache) = ot_value_cache_count(cache) then let
        val () = gpos_pair_sets_dispose(sets)
    in
        PairBoundAccepted(PairGlyphsAt(info, table, cache))
    end else
        reject(info, sets, table, cache)

(* One check per set: its rows [start, start+2*count) must lie in the m rows. The row total of
   the raw parse makes it true; it is checked here once so that queries index by type. The start
   is tested against the rows first so that the sum is never formed past them. The set's span is bound
   to the image and its records to the span here too (once per set, at parse): the search of a set at
   query time reads it with no comparison. *)
fun typed{bn,im,n,m,j,i:nat | im <= bn; im <= SZ_MAX; j <= m; m <= SZ_MAX; i < n}{w:int} .<n-i,0>. (
    index: int(i),
    b: !BufN(bn),
    image: int(im),
    info: GposPairInfoOf(im, n),
    sets: GposPairSets(n, n),
    table: GposPairTable(im, n, m, w),
    cache: OtValueCache(m, j),
    set: GposPairSet,
    capacity: int(m)
):<1> GposPairBoundRead(im) = let
    val s = set.start
    and c = set.count
    and sets_n = gpos_pair_sets_count(sets)
    val sp = ot_span_lift(set.span)
    val (pf | records) = arith_mul_bounded{65535,34}(c, gpos_pair_table_width(table))
    prval () = mul_elim(pf)
in
    if not(ot_span_in(image, sp)) then
        reject(info, sets, table, cache)
    else if records > sp.length - 2 then
        reject(info, sets, table, cache)
    else if s > capacity then
        reject(info, sets, table, cache)
    else if 2 * c <= capacity - s then let
        val () =
            gpos_pair_table_put(table, index, @{span = sp, count = c, start = s, floor = set.floor})
    in
        (* the next index is written as the sets that are left less one: index < n *)
        fill(sets_n - ((sets_n - index) - 1), b, image, info, sets, table, cache, capacity)
    end else
        reject(info, sets, table, cache)
end
and fill{bn,im,n,m,j,i:nat | im <= bn; im <= SZ_MAX; i <= n; j <= m; m <= SZ_MAX}{w:int} .<n-i,1>. (
    index: int(i),
    b: !BufN(bn),
    image: int(im),
    info: GposPairInfoOf(im, n),
    sets: GposPairSets(n, n),
    table: GposPairTable(im, n, m, w),
    cache: OtValueCache(m, j),
    capacity: int(m)
):<1> GposPairBoundRead(im) =
    if index = gpos_pair_sets_count(sets) then
        complete(info, sets, table, cache)
    else let
        val set = gpos_pair_sets_get(sets, index)
    in
        case+ gpos_pair_set_values(b, set, info.formats, cache) of
        | ~PairValuesRejected(e) => let
                val () = gpos_pair_sets_dispose(sets)
                and () = gpos_pair_table_dispose(table)
            in
                PairBoundRejected(e)
            end
        | ~PairValuesPartial(next) => typed(index, b, image, info, sets, table, next, set, capacity)
    end

implement gpos_pair_set_ingest{bn,im,n,m}(b, image, info, sets, count) = let
    val rows = gpos_pair_sets_count(sets)
in
    fill(
        0,
        b,
        image,
        info,
        sets,
        gpos_pair_table_make{im,n,m}(rows, info.formats.stride + 2),
        ot_value_cache_make(count),
        count
    )
end
