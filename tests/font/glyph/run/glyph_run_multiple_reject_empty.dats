#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"

(* A sequence of no glyphs. *)
fn rejected_multiple(run: GlyphRun(1), output: !BufN(8)):<1> GlyphRunEdit(1) =
    glyph_run_multiple(run, 0, output, 0)
