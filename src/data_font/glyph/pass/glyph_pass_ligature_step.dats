#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

fn rejected{n:nat}(next: GlyphLink(n), status: GlyphPassStatus):<> GlyphLigatureStep(n) =
    @{next = next, matched = false, status = status}

fn finished{n:nat}(
    result: GlyphLigatureMerge,
    last: GlyphLink(n),
    next: GlyphLink(n)
):<> GlyphLigatureStep(n) =
    if glyph_pass_ready(result.status) then
        @{next = last, matched = true, status = GlyphPassApplied()}
    else
        rejected{n}(next, result.status)

fn weighed{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphLigatureKind,
    next: GlyphLink(n),
    last: GlyphLink(n)
):<1> GlyphLigatureStep(n) =
    if not(glyph_ligature_weights(m, s, nodes, count, weights)) then
        rejected{n}(next, GlyphPassReference())
    else let
        val result = glyph_ligature_merge(s, meta, nodes, weights, count, glyph, kind)
        val () = meta := result.meta
    in
        finished{n}(result, last, next)
    end

fn applied{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535),
    next: GlyphLink(n),
    last: GlyphLink(n)
):<1> GlyphLigatureStep(n) = let
    val kind = glyph_ligature_kind(m, s, nodes, count)
in
    case+ kind of
    | LigatureUnread() => rejected{n}(next, GlyphPassReference())
    | LigatureCompound() => weighed(m, s, meta, nodes, weights, count, glyph, kind, next, last)
    | LigatureBaseMarks() => weighed(m, s, meta, nodes, weights, count, glyph, kind, next, last)
    | LigatureMarks() => weighed(m, s, meta, nodes, weights, count, glyph, kind, next, last)
end

fn merged{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535),
    next: GlyphLink(n)
):<1> GlyphLigatureStep(n) =
    case+ glyph_run_selection(s, meta, nodes, count) of
    | GlyphUpdated() => (
            case+ glyph_storage_node(s, bufn_get32(nodes, count - 1)) of
            | @{found = false, at = _} => rejected{n}(next, GlyphPassReference())
            | @{found = true, at = at} => let
                    val last = glyph_storage_links(s, at)
                in
                    applied(m, s, meta, nodes, weights, count, glyph, next, last.next)
                end
        )
    | GlyphOverflow() => rejected{n}(next, GlyphPassCapacity())
    | GlyphUnchanged() => rejected{n}(next, GlyphPassReference())
    | GlyphCapacity() => rejected{n}(next, GlyphPassCapacity())
    | GlyphNode() => rejected{n}(next, GlyphPassReference())
    | GlyphDomain() => rejected{n}(next, GlyphPassDomain())
    | GlyphSource() => rejected{n}(next, GlyphPassReference())
    | GlyphOrder() => rejected{n}(next, GlyphPassReference())
    | GlyphAssociationError() => rejected{n}(next, GlyphPassReference())

(* The matched component count is a uint16 of the font: it is checked once against the q slots of
   both tables (1 <= count <= q); a count outside them is a rejected node set, as before. *)
fn merge{n,c,d:nat}{q:pos | q <= 65535; 4 * q <= c; q <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    count: natLte(65535),
    glyph: natLte(65535),
    next: GlyphLink(n)
):<1> GlyphLigatureStep(n) = let
    val failed: GlyphLigatureStep(n) = rejected{n}(next, GlyphPassReference())
in
    if count < 1 then
        failed
    else if count > slots then
        failed
    else
        merged(m, s, meta, nodes, weights, count, glyph, next)
end

fn queried
    {nb:nat}
    {n,k,c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm,tm:nat | gm <= nb; tm <= nb}
(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    input: GlyphLigatureInput(q),
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    next: GlyphLink(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureStep(n) =
    if glyph_pass_ready(input.status) then let
        val query = ot_ligation_tables_query_n(b, t, glyphs, input.count, 0, remaining)
    in
        case+ query.status of
        | LigatureMiss() => rejected{n}(next, GlyphPassApplied())
        | LigatureBudget() => rejected{n}(next, GlyphPassCapacity())
        | LigatureTableOutside() => rejected{n}(next, GlyphPassLigatureTable())
        | LigatureOffsetOutside() => rejected{n}(next, GlyphPassLigatureOffset())
        | LigatureRuleOutside() => rejected{n}(next, GlyphPassLigatureRule())
        | LigatureHit() => merge(
                m,
                s,
                meta,
                nodes,
                weights,
                slots,
                query.result.components,
                query.result.glyph,
                next
            )
    end else
        rejected{n}(next, input.status)

fn prepared
    {nb:nat}
    {n,k,c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm,tm:nat | gm <= nb; tm <= nb}
(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    node: GlyphNode(n),
    maximum: Nat,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureStep(n) = let
    val links = glyph_storage_links(s, node)
in
    if maximum = 0 then
        rejected{n}(links.next, GlyphPassApplied())
    else let
        val input = glyph_ligature_input(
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
        )
    in
        queried(b, t, m, s, meta, input, glyphs, nodes, weights, slots, links.next, remaining)
    end
end

implement glyph_ligature_step{nb}{n,k,c,d}{q}(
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
    slots,
    remaining
) = let
    val core = glyph_storage_core(s, node)
    and links = glyph_storage_links(s, node)
    val needed = ot_ligation_tables_input_n(b, t, core.glyph, remaining)
in
    case+ needed.status of
    | LigationInputReady() => prepared(
            b,
            t,
            m,
            s,
            meta,
            f,
            set,
            selection,
            node,
            needed.maximum,
            glyphs,
            nodes,
            weights,
            slots,
            remaining
        )
    | LigationInputBudget() => rejected{n}(links.next, GlyphPassCapacity())
    | LigationInputTableOutside() => rejected{n}(links.next, GlyphPassLigatureTable())
    | LigationInputOffsetOutside() => rejected{n}(links.next, GlyphPassLigatureOffset())
end
