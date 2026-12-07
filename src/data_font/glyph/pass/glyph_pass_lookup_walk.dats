#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"
staload "data_font/glyph/pass/glyph_pass_lookup_work.sats"

(* A list that does not end at -1 within meta.live hops, or a node outside the run, is rejected as GlyphPassReference. *)
fun broken(): GlyphPassWalk = @{status = GlyphPassReference(), matches = 0}

fun replace{nb,lm:nat | lm <= nb}{n:nat}(
    b: !BufN(nb),
    t: !OtSingleLookupOf(lm),
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    core: &GlyphCore
): GlyphBit = let
    val result = ot_single_lookup_query_bound(b, t, core.glyph)
in
    if not(result.matched) then
        0
    else let
        val () = glyph_storage_set_core(s, node, glyph_run_new_glyph(core, result.glyph))
    in
        1
    end
end

fun eligible{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    h: OtSingleHeader,
    selection: GlyphSelection,
    core: &GlyphCore
): bool =
    glyph_pass_selected(selection, core.mask)
        andalso glyph_metadata_allows_glyph(b, m, h.flags, h.markSet, core.glyph, core.unicodeKind)

fun visit{nb,lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtSingleLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    h: OtSingleHeader,
    selection: GlyphSelection,
    node: GlyphNode(n),
    core: &GlyphCore
): GlyphBit =
    if eligible(b, m, h, selection, core) then
        replace(b, t, s, node, core)
    else
        0

(* Every node visited takes at most one from the unmatched count, which starts at live and is never
   below the hops left; the match count is live - unmatched, so no counter is ever incremented. *)
fun walk{nb,lm:nat | lm <= nb}{n,live,k,u:nat | k <= u; u <= live}{gm:nat | gm <= nb} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !OtSingleLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    h: OtSingleHeader,
    selection: GlyphSelection,
    node: GlyphLink(n),
    unmatched: int(u)
): GlyphPassWalk =
    if left = 0 then (
        if node < 0 then
            @{status = GlyphPassApplied(), matches = live - unmatched}
        else
            broken()
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => broken()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val matched = visit(b, t, m, s, h, selection, at, core)
            in
                walk(
                    live,
                    left - 1,
                    b,
                    t,
                    m,
                    s,
                    meta,
                    h,
                    selection,
                    links.next,
                    unmatched - matched
                )
            end

implement glyph_pass_lookup_walk(b, t, m, s, meta, selection) = let
    val h = ot_single_lookup_header_of(t)
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, live, b, t, m, s, meta, h, selection, ~1, live)
    | @{at = true, done = _, node = first} =>
        walk(live, live, b, t, m, s, meta, h, selection, first, live)
    | @{at = false, done = false, node = _} => broken()
end
