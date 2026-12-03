#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"

implement glyph_position_bases_make(n) =
    GlyphPositionBases(mem_array_make_elt<GlyphLinkId>(i2sz(n), ~1), n)

implement glyph_position_bases_get{k,i}(b, i) = let
    val+ GlyphPositionBases(rows, n) = b
in
    arrayptr_get_at<GlyphLinkId>(rows, i2sz(i))
end

implement glyph_position_bases_set{k,i}(b, i, node) = let
    val+ GlyphPositionBases(rows, n) = b
in
    arrayptr_set_at<GlyphLinkId>(rows, i2sz(i), node)
end

implement glyph_position_bases_dispose(b) = let
    val+ ~GlyphPositionBases(rows, n) = b
in
    mem_array_free(rows, i2sz(n))
end

implement glyph_position_parents_make{n}(n) =
    GlyphPositionParents(mem_array_make_elt<GlyphLink(n)>(i2sz(n), ~1), n)

implement glyph_position_parents_get{n}(p, node) = let
    val+ GlyphPositionParents(rows, count) = p
in
    arrayptr_get_at<GlyphLink(n)>(rows, i2sz(node))
end

implement glyph_position_parents_set{n}(p, node, parent) = let
    val+ GlyphPositionParents(rows, count) = p
in
    arrayptr_set_at<GlyphLink(n)>(rows, i2sz(node), parent)
end

implement glyph_position_parents_dispose(p) = let
    val+ ~GlyphPositionParents(rows, count) = p
in
    mem_array_free(rows, i2sz(count))
end
