#include "data_font/glyph/pass/glyph_pass_reverse_internal.hats"

fun reverse_invariant(): GlyphReverseCount =
    @{status = GlyphPassReference(), visited = 0, matches = 0}

fun apply{n:nat}(s: !GlyphStorage(n), node: GlyphNode(n), r: GlyphReverseMatch): GlyphBit =
    if not(r.matched) then
        0
    else let
        var core: GlyphCore = glyph_storage_core(s, node)
        val () = glyph_storage_set_core(s, node, glyph_run_new_glyph(core, r.glyph))
    in
        1
    end

(* The nodes visited are live - left and the matches live - unmatched: every node visited takes at most one
   from the unmatched count, which starts at live and is never below the hops left, so no counter is
   incremented. *)
fun walk{nb,lm:nat | lm <= nb}{n,live,f,u:nat | f <= u; u <= live}{gm:nat | gm <= nb} .<f>. (
    live: int(live),
    left: int(f),
    b: !BufN(nb),
    t: !OtReverseLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    w: !GlyphContextWindow,
    remaining: &int >> int,
    node: GlyphLink(n),
    unmatched: int(u)
): GlyphReverseCount =
    if left = 0 then (
        if node < 0 then
            @{status = GlyphPassApplied(), visited = live - left, matches = live - unmatched}
        else
            reverse_invariant()
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => reverse_invariant()
        | @{found = true, at = at} => let
                val links = glyph_storage_links(s, at)
                val r =
                    glyph_reverse_query_bound{nb,lm}(b, t, m, s, meta, selection, at, w, remaining)
            in
                case+ r.status of
                | GlyphPassDomain() => @{
                        status = r.status,
                        visited = live - left,
                        matches = live - unmatched
                    }
                | GlyphPassReference() => @{
                        status = r.status,
                        visited = live - left,
                        matches = live - unmatched
                    }
                | GlyphPassCapacity() => @{
                        status = r.status,
                        visited = live - left,
                        matches = live - unmatched
                    }
                | GlyphPassApplied() => let
                        val changed = apply(s, at, r)
                    in
                        walk(
                            live,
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
                            unmatched - changed
                        )
                    end
            end

implement glyph_reverse_walk(b, t, m, s, meta, selection, w, remaining) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.tail) of
    | @{at = false, done = true, node = _} =>
        walk(live, live, b, t, m, s, meta, selection, w, remaining, ~1, live)
    | @{at = true, done = _, node = last} =>
        walk(live, live, b, t, m, s, meta, selection, w, remaining, last, live)
    | @{at = false, done = false, node = _} => reverse_invariant()
end
