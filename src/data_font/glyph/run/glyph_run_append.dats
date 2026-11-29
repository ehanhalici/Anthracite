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

fun attach{n:nat}(
    phase: GlyphRunPhase(0),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    node: GlyphNode(n),
    tail: GlyphLink(n),
    seed: GlyphSeed
): GlyphRunEdit(0) = let
    var sc: GlyphCore = glyph_run_seed_core(seed)
    val () = glyph_run_initial(s, node, sc, tail, ~1)
    val () = glyph_run_next(s, tail, node)
    val next: GlyphRunMeta = @{
        used = meta.used + 1,
        live = meta.live + 1,
        head = if ieq(meta.head, ~1) then node else meta.head,
        tail = node,
        font = meta.font,
        glyphs = meta.glyphs,
        sourceLength = meta.sourceLength,
        nextLigature = meta.nextLigature,
        properties = GlyphSourceRaw()
    }
in
    GlyphRunEdited(GlyphRun(phase, next, s), GlyphUpdated(), node)
end

fun linked{n:nat}(
    phase: GlyphRunPhase(0),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    node: GlyphNode(n),
    seed: GlyphSeed
): GlyphRunEdit(0) =
    case+ glyph_storage_link(s, meta.tail) of
    | @{at = false, done = true, node = _} => attach(phase, meta, s, node, ~1, seed)
    | @{at = true, done = _, node = tail} => attach(phase, meta, s, node, tail, seed)
    | @{at = false, done = false, node = _} =>
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphNode(), ~1)

fun room{n:nat}(
    phase: GlyphRunPhase(0),
    meta: GlyphRunMeta,
    s: GlyphStorage(n),
    seed: GlyphSeed
): GlyphRunEdit(0) = let
    val used = meta.used
    val count = glyph_storage_count(s)
in
    if used < count then
        linked(phase, meta, s, used, seed)
    else
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphCapacity(), ~1)
end

implement glyph_run_append(run, seed) = let
    val+ ~GlyphRun(phase, meta, s) = run
    var mm: GlyphRunMeta = meta
in
    if not(glyph_run_glyph(mm, seed.glyph)) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphDomain(), ~1)
    else if not(glyph_run_seed(mm, seed)) then
        GlyphRunEdited(GlyphRun(phase, meta, s), GlyphSource(), ~1)
    else
        room(phase, meta, s, seed)
end
