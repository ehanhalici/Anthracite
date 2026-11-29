#include "data_font/glyph/core/glyph_unicode_internal.hats"

(* A nominal run (phase 0) only grows by appends, so its logical order is the storage order: the walk visits the
   storage slots 0..n-1 (n is the storage's static node count) and skips the ones that hold no live node. *)
fun prepared{n:nat}(
    category: !PropertyMap(6),
    ignorables: !PropertyMap(8),
    s: !GlyphStorage(n),
    node: GlyphNode(n)
): void = let
    var core: GlyphCore = glyph_storage_core(s, node)
    val ignored = ieq(property_value(ignorables, core.scalar), 1)
    val kind = glyph_unicode_kind_of(property_value(category, core.scalar), ignored)
in
    glyph_storage_set_core(s, node, glyph_unicode_core(core, kind, ignored))
end

fun walk{n,m,i:nat | i + m <= n} .<m>. (
    left: int(m),
    category: !PropertyMap(6),
    ignorables: !PropertyMap(8),
    s: !GlyphStorage(n),
    node: int(i)
): void =
    if left = 0 then
        ()
    else let
        val links = glyph_storage_links(s, node)
        val () =
            case+ links.life of
            | GlyphLive() => prepared(category, ignorables, s, node)
            | GlyphVacant() => ()
            | GlyphRemoved() => ()
    in
        walk(left - 1, category, ignorables, s, node + 1)
    end

implement glyph_unicode_walk(category, ignorables, s, meta) =
    walk(glyph_storage_count(s), category, ignorables, s, 0)
