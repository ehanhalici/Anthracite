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

fun accepted{n,c:nat}{k:pos | 4 * k <= c}(
    phase: GlyphRunPhase(1),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    glyph: int
): GlyphRunEdit(1) =
    if count = 1 then
        glyph_run_single(GlyphRun(phase, meta, s), bufn_get32(nodes, 0), glyph)
    else let
        var mm: GlyphRunMeta = meta
    in
        if not(glyph_run_cluster_merge(s, mm, nodes, count)) then
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphOrder())
        else let

        in
            case+ glyph_run_merge(s, mm, nodes, count, glyph) of
            | ~MetaUpdated(updated) => GlyphRunEdited(GlyphRun(phase, updated, s), GlyphUpdated())
            | ~MetaRejected() => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
        end
    end

fun edited{n,c,k:nat | 4 * k <= c}(
    phase: GlyphRunPhase(1),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    glyph: int
): GlyphRunEdit(1) = let
    var mm: GlyphRunMeta = meta
in
    case+ glyph_run_selection(s, mm, nodes, count) of
    | GlyphUpdated() =>
        if count >= 1 then
            accepted(phase, meta, s, nodes, count, glyph)
        else
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode())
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
fun parsed{n,c:nat}(
    phase: GlyphRunPhase(1),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    nodes: !BufN(c),
    count: int,
    glyph: int
): GlyphRunEdit(1) = let
    val k = airlock_int(count)
in
    if k >= 1 then (
        if 4 * k <= bufn_capacity(nodes) then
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
