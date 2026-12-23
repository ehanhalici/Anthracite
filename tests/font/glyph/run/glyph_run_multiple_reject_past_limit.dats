#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"

(* A sequence past the output limit, from a table that would hold it. *)
fn rejected_multiple(run: GlyphRun(1), output: !BufN(1073741828)):<1> GlyphRunEdit(1) =
    glyph_run_multiple(run, 0, output, 268435457)
