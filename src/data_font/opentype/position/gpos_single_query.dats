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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"

fun bound_query{nb,m,t,n:nat | m <= nb}(
    b: !BufN(nb),
    info: GposSingleInfoOf(m, t, n),
    cache: !OtValueCache(n, n),
    glyph: int
): GposSingleView =
    case+ info.encoding of
    | PositionUniform() => let
            val c = ot_coverage_index_bound{nb,m}(b, info.coverage, glyph)
        in
            if not(c.found) then
                @{matched = false, value = ot_value_zero()}
            else
                @{matched = true, value = ot_value_cache_get(cache, 0)}
        end
    | PositionIndexed() => let
            val slot = ot_coverage_slot_bound{nb,m}{t}(b, info.coverage, glyph)
        in
            if slot.found then
                @{matched = true, value = ot_value_cache_get(cache, slot.at)}
            else
                @{matched = false, value = ot_value_zero()}
        end

fun image_log(): GposSingleView = let
    val () = println!("event=gpos_single status=rejected reason=image_shorter_than_table")
in
    @{matched = false, value = ot_value_zero()}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun checked{nb,m,t,n:nat}(
    b: !BufN(nb),
    info: GposSingleInfoOf(m, t, n),
    cache: !OtValueCache(n, n),
    glyph: int
): GposSingleView =
    if info.image <= bufn_capacity(b) then
        bound_query{nb,m,t,n}(b, info, cache, glyph)
    else
        image_log()

implement gpos_single_query_n(b, table, glyph) = let
    val+ GposSingle(info, cache) = table
in
    checked(b, info, cache, glyph)
end

implement gpos_single_query(b, table, glyph) = let
    val () = buf_index_borrow(b)
    val r = gpos_single_query_n(b, table, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gpos_single_dispose(table) = let
    val+ ~GposSingle(info, cache) = table
in
    ot_value_cache_dispose(cache)
end

implement gpos_single_glyphs(table) = let
    val+ GposSingle(info, cache) = table
in
    info.glyphs
end
