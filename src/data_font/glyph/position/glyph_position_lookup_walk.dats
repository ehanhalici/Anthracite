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
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_filter.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"
staload "data_font/opentype/position/gpos_image_bind.sats"

fun candidate{nb:nat}{m:nat | m <= nb}{n,k:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionTables(m, k, k),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    h: OtLookupInfo(2),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    bases: !GlyphPositionBases(k)
): GlyphPairStep = let
    var core: GlyphCore = glyph_storage_core(s, node)
    val links = glyph_storage_links(s, node)
in
    if glyph_position_eligible(b, metadata, h.flags, h.markSet, selection, core) then
        glyph_position_lookup_tables(
            b,
            t,
            metadata,
            s,
            meta,
            scale,
            c,
            h.flags,
            h.markSet,
            selection,
            d,
            node,
            bases
        )
    else
        @{status = PositionReady(), next = links.next, matched = false}
end

(* One node's contribution to the match count: 1 when a table matched there, else 0. *)
fun contribution(result: GlyphPairStep): GlyphBit = if result.matched then 1 else 0

(* Every node visited takes at most one from the unmatched count, which starts at live and is never below the
   hops left; the match count is live - unmatched, so no counter is ever incremented. A walk that fails reports
   no matches. *)
fun walk{nb:nat}{m:nat | m <= nb}{n,k,live,u,r:nat | r <= u; u <= live}{gm:nat | gm <= nb} .<r>. (
    live: int(live),
    left: int(r),
    b: !BufN(nb),
    t: !OtPositionTables(m, k, k),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    h: OtLookupInfo(2),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphLinkId,
    bases: !GlyphPositionBases(k),
    unmatched: int(u)
): GlyphPositionWalk =
    if node = ~1 then
        @{status = PositionReady(), matches = live - unmatched}
    else if left = 0 then
        @{status = PositionReference(), matches = 0}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), matches = 0}
        | @{found = true, at = at} => let
                val result =
                    candidate(b, t, metadata, s, meta, scale, c, h, selection, d, at, bases)
                val () = glyph_position_lookup_refresh(b, t, metadata, s, at, selection, bases)
            in
                if not(glyph_position_ready(result.status)) then
                    @{status = result.status, matches = 0}
                else
                    walk(
                        live,
                        left - 1,
                        b,
                        t,
                        metadata,
                        s,
                        meta,
                        scale,
                        c,
                        h,
                        selection,
                        d,
                        result.next,
                        bases,
                        unmatched - contribution(result)
                    )
            end

fun walked{nb:nat}{lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection
): GlyphPositionWalk = let
    val+ OtPositionLookupAt(h, a, glyphs, tables) = t
    val+ OtPositionTables(pf, gc | rows, count, filled) = tables
    val bases = glyph_position_bases_make(count)
    val live = meta.live
    val result =
        walk(live, live, b, tables, m, s, meta, scale, c, h, selection, d, meta.head, bases, live)
    val () = glyph_position_bases_dispose(bases)
in
    result
end

(* The lookup was bound to the first lm bytes of its image: the one comparison of the lookup query,
   after which every subtable and coverage is read with no comparison. *)
fun checked{nb:nat}{lm:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lm: int(lm),
    t: !OtPositionLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection
): GlyphPositionWalk =
    if gpos_image_fits(b, lm) then
        walked(b, t, m, s, meta, scale, c, selection, d)
    else let
        val () = gpos_image_refused()
    in
        @{status = PositionReference(), matches = 0}
    end

implement glyph_position_lookup_walk(b, t, m, s, meta, scale, c, selection, d) = let
    val+ OtPositionLookup(lm, inner) = t
in
    checked(b, lm, inner, m, s, meta, scale, c, selection, d)
end
