#include "data_font/glyph/pass/glyph_pass_reverse_internal.hats"

fun reverse_invariant(): GlyphReverseCount =
    @{status = GlyphPassReference(), visited = 0, matches = 0}

fun apply{n:nat}(s: !GlyphStorage(n), node: GlyphNode(n), r: GlyphReverseMatch): int =
    if not(r.matched) then
        0
    else let
        var core: GlyphCore = glyph_storage_core(s, node)
        val () = glyph_storage_set_core(s, node, glyph_run_new_glyph(core, r.glyph))
    in
        1
    end

fun walk{nb:nat}{n,f:nat}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    w: !GlyphContextWindow,
    remaining: &int >> int,
    node: GlyphLink(n),
    visited: int,
    matches: int
): GlyphReverseCount =
    if left = 0 then (
        if node < 0 then
            @{status = GlyphPassApplied(), visited = visited, matches = matches}
        else
            reverse_invariant()
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => reverse_invariant()
        | @{found = true, at = at} => let
                val links = glyph_storage_links(s, at)
                val r = glyph_reverse_query(b, t, m, s, meta, selection, at, w, remaining)
            in
                case+ r.status of
                | GlyphPassDomain() => @{status = r.status, visited = visited, matches = matches}
                | GlyphPassReference() => @{status = r.status, visited = visited, matches = matches}
                | GlyphPassCapacity() => @{status = r.status, visited = visited, matches = matches}
                | GlyphPassApplied() => let
                        val changed = apply(s, at, r)
                    in
                        walk(
                            left - 1,
                            b,
                            t,
                            m,
                            s,
                            meta,
                            selection,
                            w,
                            remaining,
                            links.previous,
                            iadd(visited, 1),
                            iadd(matches, changed)
                        )
                    end
            end

implement glyph_reverse_walk(b, t, m, s, meta, selection, w, remaining) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.tail) of
    | @{at = false, done = true, node = _} =>
        walk(live, b, t, m, s, meta, selection, w, remaining, ~1, 0, 0)
    | @{at = true, done = _, node = last} =>
        walk(live, b, t, m, s, meta, selection, w, remaining, last, 0, 0)
    | @{at = false, done = false, node = _} => reverse_invariant()
end
