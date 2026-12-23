#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

fn eligible{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    first: GlyphNode(n),
    node: GlyphNode(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureAffinity = let
    val core = glyph_storage_core(s, node)
in
    if glyph_pass_selected(selection, core.mask) then
        glyph_ligature_affinity(b, m, s, meta, f, set, first, node, remaining)
    else
        LigatureIncompatible()
end

(* count words are filled, count <= q: the next one fits while count < q (4*q <= c, q <= d, q <= 65535). *)
fun walk
    {nb:nat}
    {n,k,c,d:nat}
    {j,q:pos | j <= q; q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
    .<k>.
(
    left: int(k),
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    first: GlyphNode(n),
    node: GlyphLink(n),
    maximum: Nat,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    slots: int(q),
    count: int(j),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureInput(q) =
    if node < 0 then
        @{count = count, status = GlyphPassApplied()}
    else if count >= maximum then
        @{count = count, status = GlyphPassApplied()}
    else if left = 0 then
        @{count = count, status = GlyphPassReference()}
    else let
        val steps = remaining
    in
        if steps <= 0 then
            @{count = count, status = GlyphPassCapacity()}
        else let
            val () = remaining := steps - 1
            val core = glyph_storage_core(s, node)
            and links = glyph_storage_links(s, node)
        in
            if not(glyph_metadata_allows_glyph(b, m, f, set, core.glyph, core.unicodeKind)) then
                walk(
                    left - 1,
                    b,
                    m,
                    s,
                    meta,
                    f,
                    set,
                    selection,
                    first,
                    links.next,
                    maximum,
                    glyphs,
                    nodes,
                    slots,
                    count,
                    remaining
                )
            else
                case+ eligible(b, m, s, meta, f, set, selection, first, node, remaining) of
                | LigatureIncompatible() => @{count = count, status = GlyphPassApplied()}
                | LigatureAffinityCapacity() => @{count = count, status = GlyphPassCapacity()}
                | LigatureCompatible() =>
                    if count < slots then let
                        val () = arrayptr_set_at<natLte(65535)>(glyphs, i2sz(count), core.glyph)
                        and () = bufn_set32(nodes, count, node)
                    in
                        walk(
                            left - 1,
                            b,
                            m,
                            s,
                            meta,
                            f,
                            set,
                            selection,
                            first,
                            links.next,
                            maximum,
                            glyphs,
                            nodes,
                            slots,
                            count + 1,
                            remaining
                        )
                    end else
                        @{count = count, status = GlyphPassCapacity()}
        end
    end

implement glyph_ligature_input(
    b,
    m,
    s,
    meta,
    f,
    set,
    selection,
    node,
    maximum,
    glyphs,
    nodes,
    slots,
    remaining
) = let
    val core = glyph_storage_core(s, node)
    and links = glyph_storage_links(s, node)
    val () = arrayptr_set_at<natLte(65535)>(glyphs, i2sz(0), core.glyph)
    and () = bufn_set32(nodes, 0, node)
    val live = meta.live
in
    walk(
        live,
        b,
        m,
        s,
        meta,
        f,
        set,
        selection,
        node,
        links.next,
        maximum,
        glyphs,
        nodes,
        slots,
        1,
        remaining
    )
end
