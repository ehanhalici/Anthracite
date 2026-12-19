#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

fun walk{n,f:nat} .<f>. (
    left: int(f),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphLink(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextNode =
    if node < 0 then
        @{status = GlyphPassApplied(), node = ~1}
    else if left = 0 then
        @{status = GlyphPassReference(), node = ~1}
    else if ige(node, meta.used) then
        @{status = GlyphPassReference(), node = ~1}
    else let
        val links = glyph_storage_links(s, node)
    in
        case+ links.life of
        | GlyphLive() => @{status = GlyphPassApplied(), node = node}
        | GlyphVacant() => @{status = GlyphPassReference(), node = ~1}
        | GlyphRemoved() => let
                val steps = remaining
            in
                if steps <= 0 then
                    @{status = GlyphPassCapacity(), node = ~1}
                else let
                    val () = remaining := steps - 1
                in
                    walk(left - 1, s, meta, links.next, remaining)
                end
            end
    end

implement glyph_substitution_next(run, node, remaining) = let
    val+ GlyphRun(phase, meta0, s) = run
    var meta: GlyphRunMeta = meta0
in
    case+ glyph_storage_link(s, node) of
    | @{at = false, done = true, node = _} => @{status = GlyphPassApplied(), node = ~1}
    | @{at = true, done = _, node = first} => let
            val fuel = meta.used
        in
            walk(fuel, s, meta, first, remaining)
        end
    | @{at = false, done = false, node = _} => @{status = GlyphPassReference(), node = ~1}
end
