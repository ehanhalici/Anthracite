#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"

fun selected{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): bool = let
    val core = glyph_storage_core(s, node)
in
    glyph_pass_selected(selection, core.mask)
        andalso glyph_metadata_allows_glyph(b, m, f, set, core.glyph, core.unicodeKind)
end

fun step{nb:nat}{n,j,c,d:nat}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(tm, j, j),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    remaining: &int >> _
): GlyphLigatureStep(n) =
    if selected(b, m, s, node, f, set, selection) then
        glyph_ligature_step(
            b,
            t,
            m,
            s,
            meta,
            f,
            set,
            selection,
            node,
            glyphs,
            nodes,
            weights,
            remaining
        )
    else let
        val links = glyph_storage_links(s, node)
    in
        @{next = links.next, matched = false, status = GlyphPassApplied()}
    end

fun matched_bit{n:int}(r: GlyphLigatureStep(n)): GlyphBit = if r.matched then 1 else 0

(* Every node visited takes at most one from the unmatched count, which starts at live and is never below
   the hops left. The visited nodes are live - left and the matches live - unmatched; they are written
   once, where the walk reaches the end of the list, so no counter is incremented. *)
fun walk{nb:nat}{n,j,live,k,u,c,d:nat | k <= u; u <= live}{gm,tm:nat | gm <= nb; tm <= nb} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !OtLigationTables(tm, j, j),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphLink(n),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    remaining: &int >> _,
    unmatched: int(u),
    visited: &int >> _,
    matches: &int >> _
): GlyphPassStatus =
    if node < 0 then let
        val () = visited := live - left
        and () = matches := live - unmatched
    in
        GlyphPassApplied()
    end else if left = 0 then
        GlyphPassReference()
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => GlyphPassReference()
        | @{found = true, at = at} =>
            if ile(remaining, 0) then
                GlyphPassCapacity()
            else let
                val () = remaining := isub(remaining, 1)
                val result =
                    step(b, t, m, s, meta, f, set, selection, at, glyphs, nodes, weights, remaining)
            in
                case+ result.status of
                | GlyphPassApplied() => walk(
                        live,
                        left - 1,
                        b,
                        t,
                        m,
                        s,
                        meta,
                        f,
                        set,
                        selection,
                        result.next,
                        glyphs,
                        nodes,
                        weights,
                        remaining,
                        unmatched - matched_bit{n}(result),
                        visited,
                        matches
                    )
                | GlyphPassDomain() => result.status
                | GlyphPassReference() => result.status
                | GlyphPassCapacity() => result.status
            end

implement glyph_ligature_walk(
    b,
    t,
    m,
    s,
    meta,
    f,
    set,
    selection,
    glyphs,
    nodes,
    weights,
    visited,
    matches
) = let
    var remaining: int = GLYPH_WORK_BUDGET
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} => walk(
            live,
            live,
            b,
            t,
            m,
            s,
            meta,
            f,
            set,
            selection,
            ~1,
            glyphs,
            nodes,
            weights,
            remaining,
            live,
            visited,
            matches
        )
    | @{at = true, done = _, node = first} => walk(
            live,
            live,
            b,
            t,
            m,
            s,
            meta,
            f,
            set,
            selection,
            first,
            glyphs,
            nodes,
            weights,
            remaining,
            live,
            visited,
            matches
        )
    | @{at = false, done = false, node = _} => GlyphPassReference()
end
