#include "font/glyph/core/glyph_window_test.hats"
staload "data_font/glyph/run/glyph_run_storage.sats"
fun window_test_failed(): GlyphContextWindow = anth_die_box()
implement window_test_make(limits) = case+ glyph_window_make(limits) of
  | ~WindowAllocated(w) => w | ~WindowRejected(status) => window_test_failed()
implement window_test_gather(b,m,run,o,node,w,remaining) = let val+ GlyphRun(phase,meta,storage)=run
in case+ glyph_storage_node(storage,node) of
  | ~GlyphNodeAbsent() => @{status=WindowReference(),start=0,count=0,input=0}
  | ~GlyphNodeAt(at) => glyph_window_gather(b,m,storage,meta,o,at,w,remaining) end
