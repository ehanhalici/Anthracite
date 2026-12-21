#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_anchor.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"

fn based{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposMarkLigatureOf(m),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    parent: GlyphNode(n)
):<1> GlyphMarkStep = let
    val core = glyph_storage_core(s, node)
    and base = glyph_storage_core(s, parent)
    val count = gpos_mark_ligature_components_bound(b, t, base.glyph)
    val component = glyph_position_mark_component(s, meta, node, parent, count)
    val query = gpos_mark_ligature_query_bound(b, t, core.glyph, base.glyph, component)
in
    if not(query.matched) then
        @{status = PositionReady(), matched = false}
    else let
        val cross = glyph_position_mark_cross(s, meta, c, parent)
        val status =
            glyph_position_anchor_attach(b, scale, c, cross, node, parent, query.mark, query.target)
    in
        @{status = status, matched = true}
    end
end

implement glyph_position_mark_ligature_step(b, t, s, meta, scale, c, node, parent) =
    if ieq(parent, ~1) then
        @{status = PositionReady(), matched = false}
    else
        case+ glyph_storage_node(s, parent) of
        | @{found = false, at = _} => @{status = PositionReference(), matched = false}
        | @{found = true, at = at} => based(b, t, s, meta, scale, c, node, at)
