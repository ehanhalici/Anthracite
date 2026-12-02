#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_arabic_work.sats"
staload "data_font/glyph/core/glyph_arabic.sats"

implement glyph_arabic_prepare(map, plan, context, run) = let
    val+ ~GlyphRun(phase, meta, s) = run
    var m: GlyphRunMeta = meta
    val () = glyph_arabic_walk(map, plan, context, s, m)
in
    GlyphRun(RunSubstitution(), meta, s)
end
