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
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"

(* Vacant is the transient placeholder of an array_exch loan and carries no payload: it is never a base candidate. *)
fun accepted{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayload,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    core: &GlyphCore,
    previous: GlyphLink(n)
): bool =
    case+ p of
    | PositionPayloadVacant() => false
    | PositionPayloadBase(t) =>
        glyph_position_mark_base_accept(m, s, core, previous)
            orelse gpos_mark_matrix_target_n(b, t, core.glyph)
    | PositionPayloadLigature(t) =>
        not(core.multiplied)
            orelse ieq(core.component, 0)
            orelse igt(gpos_mark_ligature_components_n(b, t, core.glyph), 0)
    | PositionPayloadSingle(t) => false
    | PositionPayloadPair(t) => false
    | PositionPayloadCursive(t) => false
    | PositionPayloadMark(t) => false

(* The table at index count - left is the next one: left tables remain of the count. *)
fun walk{nb:nat}{n,k,f:nat | f <= k}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    t: !OtPositionTables(k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    previous: GlyphLink(n),
    bases: !GlyphPositionBases(k)
): void = let
    val+ OtPositionTables(pf, gc | rows, count, filled) = t
in
    if left = 0 then
        ()
    else let
        val index = count - left
        var loan: OtPositionPayload = PositionPayloadVacant()
        val () = array_exch_at<OtPositionPayload>(!rows, i2sz(index), loan)
        val keep = accepted(b, loan, m, s, core, previous)
        val () = array_exch_at<OtPositionPayload>(!rows, i2sz(index), loan)
        val () = ot_position_payload_dispose(loan)
        val () =
            if keep then
                glyph_position_bases_set(bases, index, node)
            else
                ()
    in
        walk(left - 1, b, t, m, s, node, core, previous, bases)
    end
end

implement glyph_position_lookup_refresh(b, t, m, s, node, selection, bases) = let
    var core: GlyphCore = glyph_storage_core(s, node)
    val links = glyph_storage_links(s, node)
in
    if glyph_position_is_mark(m, core) orelse not(glyph_pass_selected(selection, core.mask)) then
        ()
    else let
        val+ OtPositionTables(pf, gc | rows, count, filled) = t
    in
        walk(count, b, t, m, s, node, core, links.previous, bases)
    end
end
