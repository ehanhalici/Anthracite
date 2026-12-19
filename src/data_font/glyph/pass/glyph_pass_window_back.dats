#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_work.sats"

(* The filled slots fit the columns (4*i <= c); a slot is written only below capacity / 4, so the count after it
   still does. *)
fun walk{nb:nat}{n,k,c,i:nat | c <= SZ_MAX; 4 * i <= c}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphLink(n),
    maximum: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    count: int(i),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowRows(c) =
    if node < 0 then
        @{status = WindowReady(), count = count, input = 0}
    else if ige(count, maximum) then
        @{status = WindowReady(), count = count, input = 0}
    else if left = 0 then
        @{status = WindowReference(), count = 0, input = 0}
    else let
        val steps = remaining
    in
        if steps <= 0 then
            @{status = WindowCapacity(), count = 0, input = 0}
        else let
            val () = remaining := steps - 1
            val core = glyph_storage_core(s, node)
            and links = glyph_storage_links(s, node)
        in
            if not(glyph_metadata_allows_glyph(b, m, o.flags, o.set, core.glyph, core.unicodeKind))
            then
                walk(
                    left - 1,
                    b,
                    m,
                    s,
                    meta,
                    o,
                    links.previous,
                    maximum,
                    glyphs,
                    nodes,
                    count,
                    remaining
                )
            else if count < bufn_capacity(glyphs) / 4 then let
                val () = glyph_window_write(s, node, glyphs, nodes, count)
            in
                walk(
                    left - 1,
                    b,
                    m,
                    s,
                    meta,
                    o,
                    links.previous,
                    maximum,
                    glyphs,
                    nodes,
                    count + 1,
                    remaining
                )
            end else
                @{status = WindowCapacity(), count = 0, input = 0}
        end
    end

implement glyph_window_back(b, m, s, meta, o, node, maximum, glyphs, nodes, remaining) = let
    val links = glyph_storage_links(s, node)
    val live = meta.live
in
    let
        val result =
            walk(live, b, m, s, meta, o, links.previous, maximum, glyphs, nodes, 0, remaining)
    in
        if not(glyph_window_status_valid(result.status)) then
            result
        else let
            val () = glyph_window_reverse(glyphs, nodes, result.count)
        in
            result
        end
    end
end
