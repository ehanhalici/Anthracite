#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

fn accepted{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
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

fn edited{n,c:nat | c <= SZ_MAX}{k:pos | 4 * k <= c}(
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
    | GlyphUpdated() => accepted(phase, meta, s, nodes, count, glyph)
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
fn parsed{n,c:nat}{k:int}(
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
            edited(phase, meta, s, nodes, k, glyph)
        else
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
    ) else
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
end

implement glyph_run_ligate(run, nodes, count, glyph) = let
    val+ ~GlyphRun(phase, meta, s) = run
    var mm: GlyphRunMeta = meta
in
    if not(glyph_run_glyph(mm, glyph)) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain())
    else
        parsed(phase, meta, s, nodes, count, glyph)
end
