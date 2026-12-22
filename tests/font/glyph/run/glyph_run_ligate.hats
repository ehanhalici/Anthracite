(* One merge of chosen nodes into a ligature. The program merges through a lookup pass
   (glyph_pass_ligature), which weighs the components itself; these fixtures merge by hand. *)
#ifndef ANTHRACITE_TEST_GLYPH_RUN_LIGATE_HATS
#define ANTHRACITE_TEST_GLYPH_RUN_LIGATE_HATS
staload "mem.sats"
#include "mem_array.hats"
staload "foundation/arith.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

(* The entry of the step with left entries still to weigh is k - left. *)
fun ligate_weights{n,c,d,k,l:nat | 4 * k <= c; k <= d; l <= k} .<l>. (
    left: int(l),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    values: !arrayptr(GlyphComponents, d),
    count: int(k)
):<!wrt> bool =
    if left = 0 then
        true
    else let
        val i = count - left
    in
        case+ glyph_storage_node(s, bufn_get32(nodes, i)) of
        | @{found = false, at = _} => false
        | @{found = true, at = node} => let
                val core = glyph_storage_core(s, node)
                val () =
                    arrayptr_set_at<GlyphComponents>(values, i2sz(i), glyph_component_weight(core))
            in
                ligate_weights(left - 1, s, nodes, values, count)
            end
    end

fn ligate_weighed{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    values: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphMetaOutcome =
    if ligate_weights(count, s, nodes, values, count) then
        glyph_run_merge_counted(s, meta, nodes, values, count, glyph, MergeLigature())
    else
        MetaRejected()

fn glyph_run_merge{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphMetaOutcome = let
    val values = mem_array_make_elt<GlyphComponents>(i2sz(count), 0)
    val updated = ligate_weighed(s, meta, nodes, values, count, glyph)
    val () = mem_array_free<GlyphComponents>(values, i2sz(count))
in
    updated
end

fn ligate_accepted{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
    phase: GlyphRunPhase(1),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphRunEdit(1) =
    if count = 1 then (
        case+ glyph_storage_node(s, bufn_get32(nodes, 0)) of
        | @{found = false, at = _} => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
        | @{found = true, at = at} => glyph_run_single(GlyphRun(phase, meta, s), at, glyph)
    ) else let
        var mm: GlyphRunMeta = meta
    in
        if not(glyph_run_cluster_merge(s, mm, nodes, count)) then
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphOrder())
        else
            case+ glyph_run_merge(s, mm, nodes, count, glyph) of
            | ~MetaUpdated(updated) => GlyphRunEdited(GlyphRun(phase, updated, s), GlyphUpdated())
            | ~MetaRejected() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
    end

fn ligate_edited{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
    phase: GlyphRunPhase(1),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphRunEdit(1) = let
    var mm: GlyphRunMeta = meta
in
    case+ glyph_run_selection(s, mm, nodes, count) of
    | GlyphUpdated() => ligate_accepted(phase, meta, s, nodes, count, glyph)
    | GlyphUnchanged() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphUnchanged())
    | GlyphCapacity() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphCapacity())
    | GlyphNode() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
    | GlyphDomain() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain())
    | GlyphSource() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphSource())
    | GlyphOrder() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphOrder())
    | GlyphAssociationError() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphAssociationError())
    | GlyphOverflow() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphOverflow())
end

(* The count is parsed once against the node table: 1 <= count and 4*count <= capacity, else GlyphNode. *)
fn ligate_parsed{n,c:nat}{k:int}(
    phase: GlyphRunPhase(1),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphRunEdit(1) = let
    val k = count
in
    if k >= 1 then (
        if k <= bufn_capacity(nodes) / 4 then
            ligate_edited(phase, meta, s, nodes, k, glyph)
        else
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
    ) else
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
end

fn glyph_run_ligate{c:nat}{k:int}(
    run: GlyphRun(1),
    nodes: !BufN(c),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphRunEdit(1) = let
    val+ ~GlyphRun(phase, meta, s) = run
    var mm: GlyphRunMeta = meta
in
    if not(glyph_run_glyph(mm, glyph)) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain())
    else
        ligate_parsed(phase, meta, s, nodes, count, glyph)
end

#endif
