#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

fun nominal{nb:nat}{im:nat | im <= nb}(
    b: !BufN(nb),
    info: SfntInfoOf(im),
    scale: GlyphScale,
    core: &GlyphCore
): GlyphPositionChange = let
    val metrics = sfnt_metrics_n(b, info, core.glyph)
in
    glyph_position_change(
        glyph_position_coordinate(scale.units, scale.xPpem, metrics.advance, 0),
        @{status = PositionReady(), value = 0},
        @{status = PositionReady(), value = 0},
        @{status = PositionReady(), value = 0},
        glyph_position_empty()
    )
end

fun walk{nb:nat}{im:nat | im <= nb}{n,k:nat} .<k>. (
    left: int(k),
    b: !BufN(nb),
    info: SfntInfoOf(im),
    scale: GlyphScale,
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n),
    node: GlyphLink(n)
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
                val value = nominal(b, info, scale, core)
                and links = glyph_storage_links(s, at)
            in
                if not(glyph_position_ready(value.status)) then
                    value.status
                else let
                    val () = glyph_position_cache_set(cache, at, value.value)
                in
                    walk(left - 1, b, info, scale, s, meta, cache, links.next)
                end
            end

implement glyph_position_nominal(face, scale, s, meta, cache) = let
    val+ SfntFace(b, info, _) = face
    val () = buf_index_borrow(b)
    val r = glyph_position_nominal_bytes(b, info, scale, s, meta, cache)
    val () = buf_unindex_borrow(b)
in
    r
end

implement glyph_position_nominal_bytes(b, info, scale, s, meta, cache) = let
    val live = meta.live
    val bound = sfnt_info_bind(info, bufn_len(b))
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} => walk(live, b, bound, scale, s, meta, cache, ~1)
    | @{at = true, done = _, node = first} => walk(live, b, bound, scale, s, meta, cache, first)
    | @{at = false, done = false, node = _} => PositionReference()
end
