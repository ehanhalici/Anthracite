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
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"

(* The table at index count - left is the next one: left tables remain of the count. *)
fun walk{nb:nat}{m:nat | m <= nb}{n,k,f:nat | f <= k}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    t: !OtPositionTables(m, k, k),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    bases: !GlyphPositionBases(k)
): GlyphPairStep = let
    val+ OtPositionTables(pf, gc | rows, count, filled) = t
in
    if left = 0 then let
        val links = glyph_storage_links(s, node)
    in
        @{status = PositionReady(), next = links.next, matched = false}
    end else let
        val index = count - left
        var loan: OtPositionPayloadOf(m) = PositionPayloadVacant()
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(index), loan)
        val result = glyph_position_lookup_payload(
            b,
            loan,
            metadata,
            s,
            meta,
            scale,
            c,
            f,
            set,
            selection,
            d,
            node,
            glyph_position_bases_get(bases, index)
        )
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(index), loan)
        val () = ot_position_payload_dispose(loan)
    in
        if result.matched orelse not(glyph_position_ready(result.status)) then
            result
        else
            walk(left - 1, b, t, metadata, s, meta, scale, c, f, set, selection, d, node, bases)
    end
end

implement glyph_position_lookup_tables(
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
    bases
) = let
    val+ OtPositionTables(pf, gc | rows, count, filled) = t
in
    walk(count, b, t, m, s, meta, scale, c, f, set, selection, d, node, bases)
end
