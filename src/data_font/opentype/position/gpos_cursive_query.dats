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

fun bound_query{nb,m,t,n:nat | m <= nb; n == 2 * t; t <= 65535}(
    b: !BufN(nb),
    c: OtCoverageBoundOf(m, t),
    cache: !OtAnchorCache(n, n),
    glyph: int
): GposCursiveView = let
    val s = ot_coverage_slot_bound{nb,m}{t}(b, c, glyph)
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

fun image_log(): GposCursiveView = let
    val () = println!("event=gpos_cursive status=rejected reason=image_shorter_than_table")
in
    @{matched = false, entry = ot_anchor_missing(), exit = ot_anchor_missing()}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun checked{nb,m,t,n:nat | n == 2 * t; t <= 65535}(
    b: !BufN(nb),
    m: int(m),
    c: OtCoverageBoundOf(m, t),
    cache: !OtAnchorCache(n, n),
    glyph: int
): GposCursiveView =
    if m <= bufn_capacity(b) then
        bound_query{nb,m,t,n}(b, c, cache, glyph)
    else
        image_log()

implement gpos_cursive_query_n(b, table, glyph) = let
    val+ GposCursive(m, c, glyphs, cache) = table
in
    checked(b, m, c, cache, glyph)
end

implement gpos_cursive_pair_n(b, table, first, second) = let
    val a = gpos_cursive_query_n(b, table, first)
    and c = gpos_cursive_query_n(b, table, second)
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

implement gpos_cursive_query(b, table, glyph) = let
    val () = buf_index_borrow(b)
    val r = gpos_cursive_query_n(b, table, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gpos_cursive_pair(b, table, first, second) = let
    val () = buf_index_borrow(b)
    val r = gpos_cursive_pair_n(b, table, first, second)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gpos_cursive_dispose(table) = let
    val+ ~GposCursive(m, c, glyphs, cache) = table
in
    ot_anchor_cache_dispose(cache)
end

implement gpos_cursive_glyphs(table) = let
    val+ GposCursive(m, c, glyphs, cache) = table
in
    glyphs
end
