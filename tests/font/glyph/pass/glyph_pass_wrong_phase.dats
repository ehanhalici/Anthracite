#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
#include "font/glyph/pass/glyph_pass_single_holder.hats"

extern fun frozen_pass{nb:nat}(b: !BufN(nb), t: !GsubSingle, run: GlyphRun(3)): GlyphPassResult(1)

implement frozen_pass(b, t, run) = glyph_pass_single(b, t, run, @{kind = GlyphAll(), mask = 0u})
