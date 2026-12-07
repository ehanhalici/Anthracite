#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

implement gpos_cursive_query_bound{nb,m}(b, table, glyph) = let
    val+ GposCursiveAt(c, glyphs, cache) = table
    val s = ot_coverage_slot_bound{nb,m}(b, c, glyph)
in
    if s.found then
        @{
            matched = true,
            entry = ot_anchor_cache_get(cache, s.at + s.at),
            exit = ot_anchor_cache_get(cache, s.at + s.at + 1)
        }
    else
        @{matched = false, entry = ot_anchor_missing(), exit = ot_anchor_missing()}
end

fun joined(a: GposCursiveView, c: GposCursiveView): GposCursivePair = let
    val exit =
        case+ a.exit.kind of
        | AnchorMissing() => false
        | AnchorPresent() => true
    val entry =
        case+ c.entry.kind of
        | AnchorMissing() => false
        | AnchorPresent() => true
in
    @{
        matched = a.matched andalso c.matched andalso exit andalso entry,
        exit = a.exit,
        entry = c.entry
    }
end

implement gpos_cursive_pair_bound{nb,m}(b, table, first, second) =
    joined(
        gpos_cursive_query_bound{nb,m}(b, table, first),
        gpos_cursive_query_bound{nb,m}(b, table, second)
    )

implement gpos_cursive_dispose_of(table) = let
    val+ ~GposCursiveAt(c, glyphs, cache) = table
in
    ot_anchor_cache_dispose(cache)
end

implement gpos_cursive_glyphs_of(table) = let
    val+ GposCursiveAt(c, glyphs, cache) = table
in
    glyphs
end
