#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"

(* A list that does not end at -1 within meta.live hops, or a node outside the run, is rejected as GlyphPassReference. *)
fun broken(): GlyphPassWalk = @{status = GlyphPassReference(), matches = 0}

fun replace{nb:nat}{n:nat}(
    b: !BufN(nb),
    t: !GsubSingle,
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    core: &GlyphCore
): int = let
    val result = gsub_single_query_n(b, t, core.glyph)
in
    if not(result.matched) then
        0
    else let
        val () = glyph_storage_set_core(s, node, glyph_run_new_glyph(core, result.glyph))
    in
        1
    end
end

fun walk{nb:nat}{n,k:nat} .<k>. (
    left: int(k),
    b: !BufN(nb),
    t: !GsubSingle,
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphLink(n),
    matches: int
): GlyphPassWalk =
    if left = 0 then (
        if node < 0 then
            @{status = GlyphPassApplied(), matches = matches}
        else
            broken()
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => broken()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val matched =
                    if glyph_pass_selected(selection, core.mask) then
                        replace(b, t, s, at, core)
                    else
                        0
            in
                walk(left - 1, b, t, s, meta, selection, links.next, iadd(matches, matched))
            end

implement glyph_pass_single_walk(b, t, s, meta, selection) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} => walk(live, b, t, s, meta, selection, ~1, 0)
    | @{at = true, done = _, node = first} => walk(live, b, t, s, meta, selection, first, 0)
    | @{at = false, done = false, node = _} => broken()
end
