#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

implement glyph_run_single(run, node, glyph) = let
    val+ @GlyphRun(phase, meta, s) = run
in
    case+ glyph_run_live(s, meta, node) of
    | @{found = false, at = _} => let
            prval () = fold@(run)
        in
            GlyphRunEdited(run, GlyphNode())
        end
    | @{found = true, at = at} =>
        if not(glyph_run_glyph(meta, glyph)) then let
            prval () = fold@(run)
        in
            GlyphRunEdited(run, GlyphDomain())
        end else let
            var old: GlyphCore = glyph_storage_core(s, at)
            val () = glyph_storage_set_core(s, at, glyph_run_new_glyph(old, glyph))
            prval () = fold@(run)
        in
            GlyphRunEdited(run, GlyphUpdated())
        end
end
