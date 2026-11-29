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

fun expand{n,c,u:nat}{k:pos | 4 * k <= c; u + k - 1 <= n}(
    phase: GlyphRunPhase(1),
    meta: &GlyphRunMeta,
    s: GlyphStorage(n),
    at: GlyphNode(n),
    node: int,
    used: int(u),
    output: !BufN(c),
    count: int(k)
): GlyphRunEdit(1) = let
    var core: GlyphCore = glyph_storage_core(s, at)
    val links = glyph_storage_links(s, at)
    val last = glyph_run_insert(s, core, used, at, links.next, output, count)
    val () = glyph_run_previous(s, links.next, last)
    val () = glyph_storage_set_core(
        s,
        at,
        glyph_run_multiple_core(core, bufn_get32(output, 0), 0, count)
    )
    val added: Nat = count - 1
    val next = glyph_run_expansion_meta(meta, node, last, added)
in
    GlyphRunEdited(GlyphRun(phase, next, s), GlyphUpdated(), at)
end

fun table{n,c,u:nat}{k:pos | u + k - 1 <= n}(
    phase: GlyphRunPhase(1),
    meta: &GlyphRunMeta,
    s: GlyphStorage(n),
    at: GlyphNode(n),
    node: int,
    output: !BufN(c),
    count: int(k),
    used: int(u)
): GlyphRunEdit(1) =
    if 4 * count > bufn_capacity(output) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain(), ~1)
    else if not(glyph_run_outputs(meta, output, count)) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain(), ~1)
    else
        expand(phase, meta, s, at, node, used, output, count)

fun fitted{n,c,u:nat}{k:pos}(
    phase: GlyphRunPhase(1),
    meta: &GlyphRunMeta,
    s: GlyphStorage(n),
    at: GlyphNode(n),
    node: int,
    output: !BufN(c),
    count: int(k),
    used: int(u)
): GlyphRunEdit(1) =
    if used + count - 1 > glyph_storage_count(s) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphCapacity(), ~1)
    else
        table(phase, meta, s, at, node, output, count, used)

(* The count is parsed once against the glyph-ID table: 1 <= k and 4*k <= capacity, else GlyphDomain. *)
implement glyph_run_multiple(run, node, output, count) = let
    val+ ~GlyphRun(phase, meta, s) = run
    val k = airlock_int(count)
    var mm: GlyphRunMeta = meta
in
    case+ glyph_run_live(s, mm, node) of
    | @{found = false, at = _} => GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode(), ~1)
    | @{found = true, at = at} =>
        if k < 1 then
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain(), ~1)
        else if k > GLYPH_RUN_OUTPUT_LIMIT then
            GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain(), ~1)
        else let
            val used = meta.used
        in
            fitted(phase, mm, s, at, node, output, k, used)
        end
end
