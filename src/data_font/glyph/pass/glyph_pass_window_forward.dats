#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

fun selected_prefix{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    first: GlyphNode(n),
    node: GlyphNode(n),
    count: int,
    input: int,
    remaining: &int >> _
): GlyphWindowRows =
    if ine(input, count) then
        @{status = WindowReady(), count = count, input = input}
    else let
        val core = glyph_storage_core(s, node)
    in
        if not(glyph_pass_selected(o.selection, core.mask)) then
            @{status = WindowReady(), count = count, input = input}
        else
            case+ glyph_ligature_affinity(b, m, s, meta, o.flags, o.set, first, node, remaining) of
            | LigatureCompatible() => @{
                    status = WindowReady(),
                    count = count,
                    input = iadd(input, 1)
                }
            | LigatureIncompatible() => @{status = WindowReady(), count = count, input = input}
            | LigatureAffinityCapacity() => @{status = WindowCapacity(), count = 0, input = 0}
    end

fun input_prefix{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    first: GlyphNode(n),
    node: GlyphNode(n),
    maximum: int,
    count: int,
    input: int,
    remaining: &int >> _
): GlyphWindowRows =
    if ige(count, maximum) then
        @{status = WindowReady(), count = count, input = input}
    else
        selected_prefix(b, m, s, meta, o, first, node, count, input, remaining)

fun walk{nb:nat}{n,k,c,s,j:nat}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    first: GlyphNode(n),
    node: GlyphLink(n),
    maximum: int,
    inputMaximum: int,
    start: int(s),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    count: int(j),
    input: int,
    remaining: &int >> _
): GlyphWindowRows =
    if node < 0 then
        @{status = WindowReady(), count = count, input = input}
    else if ige(count, maximum) then
        @{status = WindowReady(), count = count, input = input}
    else if left = 0 then
        @{status = WindowReference(), count = 0, input = 0}
    else if ile(remaining, 0) then
        @{status = WindowCapacity(), count = 0, input = 0}
    else let
        val () = remaining := isub(remaining, 1)
        val core = glyph_storage_core(s, node)
        and links = glyph_storage_links(s, node)
    in
        if not(glyph_metadata_allows_glyph(b, m, o.flags, o.set, core.glyph, core.unicodeKind)) then
            walk(
                left - 1,
                b,
                m,
                s,
                meta,
                o,
                first,
                links.next,
                maximum,
                inputMaximum,
                start,
                glyphs,
                nodes,
                count,
                input,
                remaining
            )
        else let
            val next =
                input_prefix(b, m, s, meta, o, first, node, inputMaximum, count, input, remaining)
        in
            if 4 * (start + count) + 4 <= bufn_capacity(glyphs) then let
                val () = glyph_window_write(s, node, glyphs, nodes, start + count)
            in
                if not(glyph_window_status_valid(next.status)) then
                    next
                else
                    walk(
                        left - 1,
                        b,
                        m,
                        s,
                        meta,
                        o,
                        first,
                        links.next,
                        maximum,
                        inputMaximum,
                        start,
                        glyphs,
                        nodes,
                        count + 1,
                        next.input,
                        remaining
                    )
            end else
                @{status = WindowCapacity(), count = 0, input = 0}
        end
    end

implement glyph_window_forward(
    b,
    m,
    s,
    meta,
    o,
    node,
    maximum,
    inputMaximum,
    start,
    glyphs,
    nodes,
    remaining
) = let
    val links = glyph_storage_links(s, node)
    val at = airlock_int(start)
in
    if at < 0 then let
        val () = println!("event=glyph_window_forward status=rejected reason=negative_start")
    in
        @{status = WindowReference(), count = 0, input = 0}
    end else if 4 * at + 4 <= bufn_capacity(glyphs) then let
        val () = glyph_window_write(s, node, glyphs, nodes, at)
        val live = meta.live
    in
        walk(
            live,
            b,
            m,
            s,
            meta,
            o,
            node,
            links.next,
            maximum,
            inputMaximum,
            at,
            glyphs,
            nodes,
            1,
            1,
            remaining
        )
    end else
        @{status = WindowCapacity(), count = 0, input = 0}
end
