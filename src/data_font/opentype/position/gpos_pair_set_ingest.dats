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

fun reject{n,m,j:nat | j <= m}(
    info: GposPairInfoOf(n),
    sets: GposPairSets(n, n),
    table: GposPairTable(n, m),
    cache: OtValueCache(m, j)
): GposPairRead = let
    val () = gpos_pair_sets_dispose(sets)
    and () = gpos_pair_table_dispose(table)
    and () = ot_value_cache_dispose(cache)
in
    PairRejected(ot_error(OtReference(), info.span))
end

fun complete{n,m,j:nat | j <= m}(
    info: GposPairInfoOf(n),
    sets: GposPairSets(n, n),
    table: GposPairTable(n, m),
    cache: OtValueCache(m, j)
): GposPairRead =
    if ot_value_cache_filled(cache) = ot_value_cache_count(cache) then let
        val () = gpos_pair_sets_dispose(sets)
    in
        PairAccepted(PairGlyphs(info, table, cache))
    end else
        reject(info, sets, table, cache)

(* One check per set: its rows [start, start+2*count) must lie in the m rows. The row total of
   the raw parse makes it true; it is checked here once so that queries index by type. The start
   is tested against the rows first so that the sum is never formed past them. *)
fun typed{bn,n,m,j,i:nat | j <= m; i < n} .<n-i,0>. (
    index: int(i),
    b: !BufN(bn),
    info: GposPairInfoOf(n),
    sets: GposPairSets(n, n),
    table: GposPairTable(n, m),
    cache: OtValueCache(m, j),
    set: GposPairSet,
    capacity: int(m)
): GposPairRead = let
    val s = set.start
    and c = set.count
    and sets_n = gpos_pair_sets_count(sets)
in
    if s <= capacity then (
        if 2 * c <= capacity - s then let
            val () = gpos_pair_table_put(
                table,
                index,
                @{span = set.span, count = c, start = s, floor = set.floor}
            )
        in
            (* the next index is written as the sets that are left less one: index < n *)
            fill(sets_n - ((sets_n - index) - 1), b, info, sets, table, cache, capacity)
        end else
            reject(info, sets, table, cache)
    ) else
        reject(info, sets, table, cache)
end
and fill{bn,n,m,j,i:nat | i <= n; j <= m} .<n-i,1>. (
    index: int(i),
    b: !BufN(bn),
    info: GposPairInfoOf(n),
    sets: GposPairSets(n, n),
    table: GposPairTable(n, m),
    cache: OtValueCache(m, j),
    capacity: int(m)
): GposPairRead =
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
                PairRejected(e)
            end
        | ~PairValuesPartial(next) => typed(index, b, info, sets, table, next, set, capacity)
    end

implement gpos_pair_set_ingest{bn,n,m}(b, info, sets, count) =
    fill(
        0,
        b,
        info,
        sets,
        gpos_pair_table_make{n,m}(gpos_pair_sets_count(sets)),
        ot_value_cache_make(count),
        count
    )
