#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

(* The cursor is a stored link (proven below n or -1); only the node table entries come from outside. *)
fun walk{n,c,k,i,r:nat | 4 * k <= c; i <= k} .<r>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    cursor: GlyphLink(n),
    index: int(i),
    components: int
): GlyphEditStatus =
    if index = count then
        GlyphUpdated()
    else if cursor < 0 then
        GlyphOrder()
    else if remaining = 0 then
        GlyphOrder()
    else let
        val target = bufn_get32(nodes, index)
        val links = glyph_storage_links(s, cursor)
    in
        if ine(cursor, target) then
            walk(remaining - 1, s, nodes, count, links.next, index, components)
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
                walk(
                    remaining - 1,
                    s,
                    nodes,
                    count,
                    links.next,
                    index + 1,
                    iadd(components, weight)
                )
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
                val fuel: Nat = meta.used + 1
            in
                walk(fuel, s, nodes, count, at, 0, 0)
            end
    end
