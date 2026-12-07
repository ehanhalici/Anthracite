#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_filter.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"

fun candidate{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposMarkLigatureOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    base: GlyphLinkId,
    core: &GlyphCore
): GlyphMarkStep =
    if glyph_position_eligible(b, metadata, f, set, selection, core) then
        glyph_position_mark_ligature_step(b, t, s, meta, scale, c, node, base)
    else
        @{status = PositionReady(), matched = false}

fun next_base{nb:nat}{m:nat | m <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposMarkLigatureOf(m),
    metadata: !GlyphMetadataOf(gm),
    selection: GlyphSelection,
    node: GlyphLinkId,
    base: GlyphLinkId,
    core: &GlyphCore
): GlyphLinkId =
    if glyph_position_is_mark(metadata, core) then
        base
    else if not(glyph_pass_selected(selection, core.mask)) then
        base
    else if not(core.multiplied)
        orelse ieq(core.component, 0)
        orelse igt(gpos_mark_ligature_components_bound(b, t, core.glyph), 0)
    then
        node
    else
        base

fun contribution(step: GlyphMarkStep): GlyphBit = if step.matched then 1 else 0

(* Every visited node takes at most one from the unmatched count, which starts at live and is never below the hops
   left; the match count is live - unmatched, so no counter is ever incremented. *)
fun walk{nb:nat}{m:nat | m <= nb}{n,live,k,u,gm:nat | k <= u; u <= live; gm <= nb} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !GposMarkLigatureOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    c: !GlyphPositionCache(n),
    node: GlyphLink(n),
    base: GlyphLinkId,
    unmatched: int(u)
): GlyphPositionWalk =
    if node < 0 then
        @{status = PositionReady(), matches = live - unmatched}
    else if left = 0 then
        @{status = PositionReference(), matches = 0}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), matches = 0}
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val step =
                    candidate(b, t, metadata, s, meta, scale, f, set, selection, c, at, base, core)
                val next = next_base(b, t, metadata, selection, node, base, core)
            in
                if not(glyph_position_ready(step.status)) then
                    @{status = step.status, matches = 0}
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
                        f,
                        set,
                        selection,
                        c,
                        links.next,
                        next,
                        unmatched - contribution(step)
                    )
            end

implement glyph_position_mark_ligature_walk(b, t, m, s, meta, scale, f, set, selection, c) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, live, b, t, m, s, meta, scale, f, set, selection, c, ~1, ~1, live)
    | @{at = true, done = _, node = first} =>
        walk(live, live, b, t, m, s, meta, scale, f, set, selection, c, first, ~1, live)
    | @{at = false, done = false, node = _} => @{status = PositionReference(), matches = 0}
end
