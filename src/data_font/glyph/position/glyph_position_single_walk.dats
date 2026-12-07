#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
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

(* The outcome of one node: its status and whether a value was written (1) or not (0). *)
typedef SingleApplied = @{
    status = GlyphPositionStatus,
    written = GlyphBit
}

fun apply{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposSingleOf(m),
    scale: GlyphScale,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore
): SingleApplied = let
    val query = gpos_single_query_bound(b, t, core.glyph)
in
    if not(query.matched) then
        @{status = PositionReady(), written = 0}
    else let
        val change =
            glyph_position_value(b, scale, query.value, glyph_position_cache_get(cache, node))
    in
        if glyph_position_ready(change.status) then let
            val () = glyph_position_cache_set(cache, node, change.value)
        in
            @{status = change.status, written = 1}
        end else
            @{status = change.status, written = 0}
    end
end

fun candidate{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposSingleOf(m),
    metadata: !GlyphMetadataOf(gm),
    scale: GlyphScale,
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore
): SingleApplied =
    if glyph_position_eligible(b, metadata, flags, set, selection, core) then
        apply(b, t, scale, cache, node, core)
    else
        @{status = PositionReady(), written = 0}

(* Every visited node takes at most one from the unmatched count, which starts at live and is never below the hops
   left; the match count is live - unmatched, so no counter is ever incremented. *)
fun walk{nb:nat}{m:nat | m <= nb}{n,live,k,u,gm:nat | k <= u; u <= live; gm <= nb} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !GposSingleOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: GlyphLink(n),
    unmatched: int(u)
): GlyphPositionWalk =
    if left = 0 then (
        if node < 0 then
            @{status = PositionReady(), matches = live - unmatched}
        else
            @{status = PositionReference(), matches = 0}
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), matches = 0}
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val applied =
                    candidate(b, t, metadata, scale, flags, set, selection, cache, at, core)
            in
                if not(glyph_position_ready(applied.status)) then
                    @{status = applied.status, matches = 0}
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
                        flags,
                        set,
                        selection,
                        cache,
                        links.next,
                        unmatched - applied.written
                    )
            end

implement glyph_position_single_walk(b, t, m, s, meta, scale, flags, set, selection, cache) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, live, b, t, m, s, meta, scale, flags, set, selection, cache, ~1, live)
    | @{at = true, done = _, node = first} =>
        walk(live, live, b, t, m, s, meta, scale, flags, set, selection, cache, first, live)
    | @{at = false, done = false, node = _} => @{status = PositionReference(), matches = 0}
end
