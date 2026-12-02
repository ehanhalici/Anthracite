#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

(* The cursor is a stored link (proven below n or -1); only the node table entries come from outside.
   The hops left are remaining + 1: the walk takes at most meta.used + 1 of them, so it starts at
   meta.used and ends below zero. The table entry of the step with left entries still to find is
   k - left. *)
fun walk{n,c,k,l:nat}{r:int | 4 * k <= c; l <= k; r >= ~1} .<r+1>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    cursor: GlyphLink(n),
    left: int(l),
    components: int
): GlyphEditStatus =
    if left = 0 then
        GlyphUpdated()
    else if cursor < 0 then
        GlyphOrder()
    else if remaining < 0 then
        GlyphOrder()
    else let
        val target = bufn_get32(nodes, count - left)
        val links = glyph_storage_links(s, cursor)
    in
        if ine(cursor, target) then
            walk(remaining - 1, s, nodes, count, links.next, left, components)
        else let
            val core = glyph_storage_core(s, cursor)
            val weight =
                case+ core.association of
                | Unassociated() => 1
                | LigatureMark() => 1
                | LigatureOwner() => core.components
                | LigatureForward() => 1
        in
            if igt(weight, isub(GLYPH_COMPONENT_LIMIT, components)) then
                GlyphOverflow()
            else
                walk(remaining - 1, s, nodes, count, links.next, left - 1, iadd(components, weight))
        end
    end

implement glyph_run_selection(s, meta, nodes, count) =
    if count < 1 then
        GlyphNode()
    else if igt(count, meta.live) then
        GlyphNode()
    else let
        val first = bufn_get32(nodes, 0)
    in
        case+ glyph_run_live(s, meta, first) of
        | @{found = false, at = _} => GlyphNode()
        | @{found = true, at = at} => let
                val hops: Nat = meta.used
            in
                walk(hops, s, nodes, count, at, count, 0)
            end
    end
