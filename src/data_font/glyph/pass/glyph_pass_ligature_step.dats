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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

fun rejected{n:nat}(next: GlyphLink(n), status: GlyphPassStatus): GlyphLigatureStep(n) =
    @{next = next, matched = false, status = status}

fun finished{n:nat}(
    result: GlyphLigatureMerge,
    last: GlyphLink(n),
    next: GlyphLink(n)
): GlyphLigatureStep(n) =
    case+ result.status of
    | GlyphPassApplied() => @{next = last, matched = true, status = GlyphPassApplied()}
    | GlyphPassDomain() => rejected{n}(next, GlyphPassDomain())
    | GlyphPassReference() => rejected{n}(next, GlyphPassReference())
    | GlyphPassCapacity() => rejected{n}(next, GlyphPassCapacity())

fun weighed{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphLigatureKind,
    next: GlyphLink(n),
    last: GlyphLink(n)
): GlyphLigatureStep(n) =
    if not(glyph_ligature_weights(m, s, nodes, count, weights)) then
        rejected{n}(next, GlyphPassReference())
    else let
        val result = glyph_ligature_merge(s, meta, nodes, weights, count, glyph, kind)
        val () = meta := result.meta
    in
        finished{n}(result, last, next)
    end

fun applied{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k),
    glyph: natLte(65535),
    next: GlyphLink(n),
    last: GlyphLink(n)
): GlyphLigatureStep(n) = let
    val kind = glyph_ligature_kind(m, s, nodes, count)
in
    case+ kind of
    | LigatureUnread() => rejected{n}(next, GlyphPassReference())
    | LigatureCompound() => weighed(m, s, meta, nodes, weights, count, glyph, kind, next, last)
    | LigatureBaseMarks() => weighed(m, s, meta, nodes, weights, count, glyph, kind, next, last)
    | LigatureMarks() => weighed(m, s, meta, nodes, weights, count, glyph, kind, next, last)
end

fun merged{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k),
    glyph: natLte(65535),
    next: GlyphLink(n)
): GlyphLigatureStep(n) =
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

(* The matched component count comes from the font: it is parsed once against both tables
   (1 <= count, 4*count <= capacity); a count outside them is a rejected node set, as before. *)
fun merge{n,c,d:nat}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int,
    glyph: natLte(65535),
    next: GlyphLink(n)
): GlyphLigatureStep(n) = let
    val k = airlock_int(count)
    val failed: GlyphLigatureStep(n) = rejected{n}(next, GlyphPassReference())
in
    if k >= 1 then (
        if k <= bufn_capacity(nodes) / 4 then (
            if k <= bufn_capacity(weights) / 4 then
                merged(m, s, meta, nodes, weights, k, glyph, next)
            else
                failed
        ) else
            failed
    ) else
        failed
end

fun queried{nb:nat}{n,k,c,d:nat}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    input: GlyphLigatureInput,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    next: GlyphLink(n),
    remaining: &int >> _
): GlyphLigatureStep(n) =
    case+ input.status of
    | GlyphPassApplied() => let
            val query = ot_ligation_tables_query_n(b, t, glyphs, input.count, 0, remaining)
        in
            case+ query.status of
            | LigatureMiss() => rejected{n}(next, GlyphPassApplied())
            | LigatureBudget() => rejected{n}(next, GlyphPassCapacity())
            | LigatureHit() =>
                merge(m, s, meta, nodes, weights, query.result.components, query.result.glyph, next)
        end
    | GlyphPassDomain() => rejected{n}(next, GlyphPassDomain())
    | GlyphPassReference() => rejected{n}(next, GlyphPassReference())
    | GlyphPassCapacity() => rejected{n}(next, GlyphPassCapacity())

fun prepared{nb:nat}{n,k,c,d:nat}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(tm, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n),
    maximum: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    remaining: &int >> _
): GlyphLigatureStep(n) = let
    val links = glyph_storage_links(s, node)
in
    if ieq(maximum, 0) then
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
            remaining
        )
    in
        queried(b, t, m, s, meta, input, glyphs, nodes, weights, links.next, remaining)
    end
end

implement glyph_ligature_step{nb}{n,k,c,d}(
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
) = let
    val core = glyph_storage_core(s, node)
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
            remaining
        )
    | LigationInputBudget() => let
            val links = glyph_storage_links(s, node)
        in
            rejected{n}(links.next, GlyphPassCapacity())
        end
end
