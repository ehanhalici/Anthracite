#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

fun commit{n,k:nat}(
    phase: GlyphRunPhase(1),
    original: GlyphStorage(n),
    scratch: GlyphStorage(k),
    old: &GlyphRunMeta,
    updated: &GlyphRunMeta,
    status: GlyphPassStatus,
    visited: int,
    matches: int
): GlyphPassResult(1) =
    case+ status of
    | GlyphPassApplied() => let
            val () = glyph_storage_dispose(original)
        in
            GlyphPassResult(GlyphRun(phase, updated, scratch), status, visited, matches)
        end
    | GlyphPassDomain() => let
            val () = glyph_storage_dispose(scratch)
        in
            GlyphPassResult(GlyphRun(phase, old, original), status, 0, 0)
        end
    | GlyphPassReference() => let
            val () = glyph_storage_dispose(scratch)
        in
            GlyphPassResult(GlyphRun(phase, old, original), status, 0, 0)
        end
    | GlyphPassCapacity() => let
            val () = glyph_storage_dispose(scratch)
        in
            GlyphPassResult(GlyphRun(phase, old, original), status, 0, 0)
        end

implement glyph_ligature_apply(b, t, maximum, m, phase, meta, s, f, set, selection) = let
    val count = glyph_storage_count(s)
    val scratch = glyph_storage_make(count)
    val () = glyph_storage_copy(s, scratch)
    val slots = airlock_pos(max(maximum, 1))
    val bytes = 4 * slots
    val glyphs = bufn_make(bytes)
    and nodes = bufn_make(bytes)
    val weights = bufn_make(bytes)
    var updated: GlyphRunMeta = meta
    and visited: int = 0
    and matches: int = 0
    val status = glyph_ligature_walk(
        b,
        t,
        m,
        scratch,
        updated,
        f,
        set,
        selection,
        glyphs,
        nodes,
        weights,
        visited,
        matches
    )
    val () = bufn_free(glyphs)
    and () = bufn_free(nodes)
    and () = bufn_free(weights)
in
    commit(phase, s, scratch, meta, updated, status, visited, matches)
end
