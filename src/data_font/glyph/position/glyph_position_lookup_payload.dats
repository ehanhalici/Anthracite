#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"

fn mark{nb:nat}{m:nat | m <= nb}{n:nat}{kind:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposMarkMatrixOf(kind, m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    p: GlyphMarkParent,
    next: GlyphLinkId
):<1> GlyphPairStep =
    if not(glyph_position_ready(p.status)) then
        @{status = p.status, next = next, matched = false}
    else let
        val step = glyph_position_mark_matrix_step(b, t, metadata, s, meta, scale, c, node, p.node)
    in
        @{status = step.status, next = next, matched = step.matched}
    end

implement glyph_position_lookup_payload(
    b,
    p,
    m,
    s,
    meta,
    scale,
    c,
    f,
    set,
    selection,
    d,
    node,
    base
) = let
    var core: GlyphCore = glyph_storage_core(s, node)
    val links = glyph_storage_links(s, node)
in
    case+ p of
    | PositionPayloadVacant() => @{status = PositionReference(), next = ~1, matched = false}
    | PositionPayloadSingle(t) =>
        glyph_position_lookup_single(b, t, scale, c, node, core, links.next)
    | PositionPayloadPair(t) => glyph_position_lookup_pair(
            b,
            t,
            m,
            s,
            meta,
            scale,
            c,
            f,
            set,
            selection,
            node,
            core,
            links.next
        )
    | PositionPayloadCursive(t) => glyph_position_lookup_cursive(
            b,
            t,
            m,
            s,
            meta,
            scale,
            c,
            f,
            set,
            selection,
            d,
            node,
            links.next
        )
    | PositionPayloadBase(t) =>
        mark(b, t, m, s, meta, scale, c, node, @{status = PositionReady(), node = base}, links.next)
    | PositionPayloadMark(t) => mark(
            b,
            t,
            m,
            s,
            meta,
            scale,
            c,
            node,
            glyph_position_lookup_mark(b, m, s, meta, f, set, selection, node),
            links.next
        )
    | PositionPayloadLigature(t) => let
            val step = glyph_position_mark_ligature_step(b, t, s, meta, scale, c, node, base)
        in
            @{status = step.status, next = links.next, matched = step.matched}
        end
end
