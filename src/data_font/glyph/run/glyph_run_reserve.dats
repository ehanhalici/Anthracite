#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
implement glyph_run_reserve(run,capacity) =
  if not(glyph_storage_capacity(capacity)) then GlyphRunEdited(run,GlyphCapacity(),~1) else let
    val+ ~GlyphRun(phase,meta,storage)=run
    val wanted=airlock_nat(capacity) and count=glyph_storage_count(storage)
  in if wanted <= count then GlyphRunEdited(GlyphRun(phase,meta,storage),GlyphUnchanged(),~1) else let
    val target=glyph_storage_make(wanted)
    val ()=glyph_storage_copy(storage,target)
    val ()=glyph_storage_dispose(storage)
  in GlyphRunEdited(GlyphRun(phase,meta,target),GlyphUpdated(),~1) end end
