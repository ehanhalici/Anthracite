#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"

fun pick{n:nat}(keep: bool, at: GlyphNode(n), previous: GlyphLink(n)): GlyphLink(n) =
    if keep then at else previous

fun walk{n,r:nat}{gm:nat} .<r>. (
    left: int(r),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    parents: !GlyphPositionParents(n),
    node: GlyphLink(n),
    previous: GlyphLink(n)
): GlyphPositionStatus =
    if node < 0 then
        PositionReady()
    else if left = 0 then
        PositionReference()
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => PositionReference()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val () = glyph_position_parents_set(parents, at, previous)
                val keep =
                    not(glyph_position_is_mark(m, core))
                        andalso glyph_pass_selected(selection, core.mask)
            in
                walk(
                    left - 1,
                    m,
                    s,
                    meta,
                    selection,
                    parents,
                    links.next,
                    pick{n}(keep, at, previous)
                )
            end

implement glyph_position_lookup_graph_parents(m, s, meta, selection, parents) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} => walk(live, m, s, meta, selection, parents, ~1, ~1)
    | @{at = true, done = _, node = first} => walk(live, m, s, meta, selection, parents, first, ~1)
    | @{at = false, done = false, node = _} => PositionReference()
end
