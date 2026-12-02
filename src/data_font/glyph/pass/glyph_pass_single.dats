#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/pass/glyph_pass_single.sats"

implement glyph_pass_single(b, t, run, selection) = let
    val+ GsubSingle(m, info) = t
    val+ @GlyphRun(phase, meta, s) = run
in
    if ine(info.glyphs, meta.glyphs) then let
        prval () = fold@(run)
    in
        GlyphPassResult(run, GlyphPassDomain(), 0, 0)
    end else let
        val walked = glyph_pass_single_walk(b, t, s, meta, selection)
    in
        let
            val live = glyph_pass_walk_live(walked, meta)
            prval () = fold@(run)
        in
            GlyphPassResult(run, walked.status, live, walked.matches)
        end
    end
end
