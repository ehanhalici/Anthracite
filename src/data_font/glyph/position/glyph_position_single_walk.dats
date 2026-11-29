#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_filter.sats"
staload "data_font/glyph/position/glyph_position_single_work.sats"

fun apply{nb:nat}{n:nat}(
    b: !BufN(nb),
    t: !GposSingle,
    scale: GlyphScale,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    matches: &int >> _
): GlyphPositionStatus = let
    val query = gpos_single_query_n(b, t, core.glyph)
in
    if not(query.matched) then
        PositionReady()
    else let
        val change =
            glyph_position_value(b, scale, query.value, glyph_position_cache_get(cache, node))
        val () =
            if glyph_position_ready(change.status) then let
                val () = glyph_position_cache_set(cache, node, change.value)
            in
                matches := iadd(matches, 1)
            end else
                ()
    in
        change.status
    end
end

fun walk{nb:nat}{n,k:nat}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    t: !GposSingle,
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: GlyphLink(n),
    matches: &int >> _
): GlyphPositionStatus =
    if left = 0 then (
        if node < 0 then
            PositionReady()
        else
            PositionReference()
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => PositionReference()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val status =
                    if glyph_position_eligible(b, metadata, flags, set, selection, core) then
                        apply(b, t, scale, cache, at, core, matches)
                    else
                        PositionReady()
            in
                if not(glyph_position_ready(status)) then
                    status
                else
                    walk(
                        left - 1,
                        b,
                        t,
                        metadata,
                        s,
                        meta,
                        scale,
                        flags,
                        set,
                        selection,
                        cache,
                        links.next,
                        matches
                    )
            end

implement glyph_position_single_walk(
    b,
    t,
    m,
    s,
    meta,
    scale,
    flags,
    set,
    selection,
    cache,
    matches
) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, b, t, m, s, meta, scale, flags, set, selection, cache, ~1, matches)
    | @{at = true, done = _, node = first} =>
        walk(live, b, t, m, s, meta, scale, flags, set, selection, cache, first, matches)
    | @{at = false, done = false, node = _} => PositionReference()
end
