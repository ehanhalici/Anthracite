#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_work.sats"
staload "data_font/glyph/pass/glyph_pass_window.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/core/glyph_ligation_contracts.sats"
staload "font/opentype/context/ot_context_contracts.sats"
staload "font/glyph/core/glyph_window_contracts.sats"
#include "font/opentype/context/ot_context_holder.hats"

(* The program was bound to the first m bytes of its image: the one comparison of a match. A program read
   with fewer bytes answers a no-match. *)
fun glyph_window_match{nb:nat}{kind:int}(
    b: !BufN(nb),
    p: !OtContextProgram(kind),
    w: !GlyphContextWindow,
    span: GlyphWindowSpan
): OtContextMatch(kind) = let
    val+ OtContextProgram(m, limits, inner) = p
in
    if m <= bufn_capacity(b) then
        glyph_window_match_at(b, inner, w, span)
    else let
        val+ OtContextProgramAt(info, domain, cache) = inner
    in
        ot_context_missing{kind}{0}(domain)
    end
end
