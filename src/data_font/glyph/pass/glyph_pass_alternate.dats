#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/pass/glyph_pass_sequence_work.sats"
staload "data_font/glyph/pass/glyph_pass_sequence.sats"

implement glyph_pass_alternate_at(b, t, m, run, selection, choice) = let
    val+ @GlyphRun(phase, meta, s) = run
    val status = glyph_pass_sequence_check(t, m, meta)
in
    case+ status of
    | GlyphPassApplied() => let
            val walked = glyph_pass_alternate_walk(b, t, m, s, meta, selection, choice)
        in
            let
                val live = glyph_pass_walk_live(walked, meta)
                prval () = fold@(run)
            in
                GlyphPassResult(run, walked.status, live, walked.matches)
            end
        end
    | GlyphPassDomain() => let
            prval () = fold@(run)
        in
            GlyphPassResult(run, status, 0, 0)
        end
    | GlyphPassReference() => let
            prval () = fold@(run)
        in
            GlyphPassResult(run, status, 0, 0)
        end
    | GlyphPassCapacity() => let
            prval () = fold@(run)
        in
            GlyphPassResult(run, status, 0, 0)
        end
end
