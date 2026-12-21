#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"

fn neighbor_invariant():<> GlyphNeighbor =
    @{status = NeighborNode(), node = ~1, core = glyph_core_empty()}

fn adjacent{n:nat}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    travel: GlyphTravel
):<> GlyphLink(n) = let
    val links = glyph_storage_links(s, node)
in
    case+ travel of
    | GlyphForward() => links.next
    | GlyphBackward() => links.previous
end

fun search{nb:nat}{n,k:nat}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    f: OtLookupFlags,
    set: natLte(65535),
    node: GlyphLink(n),
    travel: GlyphTravel
):<1> GlyphNeighbor =
    if node < 0 then
        glyph_neighbor_empty(NeighborEnd())
    else if left = 0 then
        neighbor_invariant()
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => neighbor_invariant()
        | @{found = true, at = at} => let
                val core = glyph_storage_core(s, at)
            in
                if glyph_metadata_allows_glyph(b, m, f, set, core.glyph, core.unicodeKind) then
                    @{status = NeighborFound(), node = node, core = core}
                else
                    search(left - 1, b, m, s, meta, f, set, adjacent(s, at, travel), travel)
            end

implement glyph_neighbor_search(b, m, s, meta, f, set, node, travel) =
    case+ glyph_run_live(s, meta, node) of
    | @{found = false, at = _} => glyph_neighbor_empty(NeighborNode())
    | @{found = true, at = at} => let
            val live = meta.live
        in
            search(live, b, m, s, meta, f, set, adjacent(s, at, travel), travel)
        end
