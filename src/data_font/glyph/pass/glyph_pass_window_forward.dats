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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

(* The input run is a prefix of the filled slots: how many slots take part in it, whether the walk may stop here. *)
typedef GlyphPrefix(k:int) = [p:nat | p <= k + 1] @{
    status = GlyphWindowStatus,
    input = int(p)
}

(* count slots are filled, the first input of them take part in the input run. *)
fn selected_prefix{nb:nat}{n:nat}{gm:nat | gm <= nb}{k,p:nat | p <= k; k <= SZ_MAX}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    first: GlyphNode(n),
    node: GlyphNode(n),
    count: int(k),
    input: int(p),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPrefix(k) =
    if input < count then
        @{status = WindowReady(), input = input}
    else let
        val core = glyph_storage_core(s, node)
    in
        if not(glyph_pass_selected(o.selection, core.mask)) then
            @{status = WindowReady(), input = input}
        else
            case+ glyph_ligature_affinity(b, m, s, meta, o.flags, o.set, first, node, remaining) of
            | LigatureCompatible() => @{status = WindowReady(), input = input + 1}
            | LigatureIncompatible() => @{status = WindowReady(), input = input}
            | LigatureAffinityCapacity() => @{status = WindowCapacity(), input = 0}
    end

fn input_prefix{nb:nat}{n:nat}{gm:nat | gm <= nb}{k,p:nat | p <= k; k <= SZ_MAX}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    first: GlyphNode(n),
    node: GlyphNode(n),
    maximum: int,
    count: int(k),
    input: int(p),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPrefix(k) =
    if ige(count, maximum) then
        @{status = WindowReady(), input = input}
    else
        selected_prefix(b, m, s, meta, o, first, node, count, input, remaining)

(* at is the first free slot: the slots filled by this walk are at - start of them, the first input of them in
   the input run (input <= at - start), and 4*at <= c: a slot is written only below capacity / 4, so the
   slot after it still fits. *)
fun walk
    {nb:nat}
    {n,k,c,s,a,p:nat | c <= SZ_MAX; s <= a; 4 * a <= c; p <= a - s}
    {gm:nat | gm <= nb}
    .<k>.
(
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
    at: int(a),
    input: int(p),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowRows(c) =
    if node < 0 then
        @{status = WindowReady(), count = at - start, input = input}
    else if ige(at - start, maximum) then
        @{status = WindowReady(), count = at - start, input = input}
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
                    first,
                    links.next,
                    maximum,
                    inputMaximum,
                    start,
                    glyphs,
                    nodes,
                    at,
                    input,
                    remaining
                )
            else let
                val next = input_prefix(
                    b,
                    m,
                    s,
                    meta,
                    o,
                    first,
                    node,
                    inputMaximum,
                    at - start,
                    input,
                    remaining
                )
            in
                if at < bufn_capacity(glyphs) / 4 then let
                    val () = glyph_window_write(s, node, glyphs, nodes, at)
                in
                    if not(glyph_window_status_valid(next.status)) then
                        @{status = next.status, count = 0, input = 0}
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
                            at + 1,
                            next.input,
                            remaining
                        )
                end else
                    @{status = WindowCapacity(), count = 0, input = 0}
            end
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
in
    if start < bufn_capacity(glyphs) / 4 then let
        val () = glyph_window_write(s, node, glyphs, nodes, start)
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
            start,
            glyphs,
            nodes,
            start + 1,
            1,
            remaining
        )
    end else
        @{status = WindowCapacity(), count = 0, input = 0}
end
