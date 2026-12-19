#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"

fn adopted{n:nat}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    v: GlyphNeighbor
):<1> GlyphMarkParent = let
    var vcore: GlyphCore = v.core
in
    case+ glyph_storage_node(s, v.node) of
    | @{found = false, at = _} => @{status = PositionReference(), node = ~1}
    | @{found = true, at = found} => @{
            status = PositionReady(),
            node =
                if glyph_position_is_mark(m, vcore)
                    andalso glyph_pass_selected(selection, v.core.mask)
                    andalso glyph_position_mark_affinity(s, meta, node, found)
                then
                    found
                else
                    ~1
        }
end

implement glyph_position_lookup_mark(b, m, s, meta, f, set, selection, node) = let
    val v = glyph_neighbor_search(
        b,
        m,
        s,
        meta,
        glyph_position_mark_flags(f),
        set,
        node,
        GlyphBackward()
    )
in
    case+ v.status of
    | NeighborFound() => adopted(m, s, meta, selection, node, v)
    | NeighborEnd() => @{status = PositionReady(), node = ~1}
    | NeighborNode() => @{status = PositionReference(), node = ~1}
    | NeighborDomain() => @{status = PositionDomain(), node = ~1}
    | NeighborReference() => @{status = PositionReference(), node = ~1}
end
