#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
implement glyph_pass_domain_check(meta,metadata,glyphs,flags,set,count) = let
  val info=glyph_metadata_info(metadata)
in if ine(meta.font,info.font) orelse ine(meta.glyphs,info.glyphs) orelse ine(meta.glyphs,glyphs)
  then GlyphPassDomain()
  else if not(glyph_metadata_run_ready(metadata,meta))
    orelse not(ot_lookup_dependencies(flags,set,glyph_metadata_capabilities(metadata))) then GlyphPassReference()
  else if igt(meta.live,idiv(GLYPH_WORK_BUDGET,iadd(count,1))) then GlyphPassCapacity()
  else GlyphPassApplied() end
implement glyph_pass_walk_live(w,meta) = case+ w.status of
  | GlyphPassApplied() => let val live=airlock_int(meta.live) in
    (* The domain check ran before the walk, so a negative count never arrives here; logged fallback. *)
    if live >= 0 then live else let val ()=println! ("event=glyph_pass_walk_live status=rejected reason=negative_live_count") in 0 end end
  | GlyphPassDomain() => 0 | GlyphPassReference() => 0 | GlyphPassCapacity() => 0
