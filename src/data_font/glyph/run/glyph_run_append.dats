#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
fun attach {n:nat}(phase: GlyphRunPhase(0),meta: GlyphRunMeta,s: GlyphStorage(n),node: GlyphNode(n),tail: GlyphLink(n),seed: GlyphSeed): GlyphRunEdit(0) = let
  val ()=glyph_run_initial(s,node,glyph_run_seed_core(seed),tail,~1)
  val ()=glyph_run_next(s,tail,node)
  val next: GlyphRunMeta= @{used=iadd(meta.used,1),live=iadd(meta.live,1),head=if ieq(meta.head,~1) then node else meta.head,
    tail=node,font=meta.font,glyphs=meta.glyphs,sourceLength=meta.sourceLength,nextLigature=meta.nextLigature,properties=GlyphSourceRaw()}
in GlyphRunEdited(GlyphRun(phase,next,s),GlyphUpdated(),node) end
fun linked {n:nat}(phase: GlyphRunPhase(0),meta: GlyphRunMeta,s: GlyphStorage(n),node: GlyphNode(n),seed: GlyphSeed): GlyphRunEdit(0) =
  case+ glyph_storage_link(s,meta.tail) of
  | ~GlyphLinkEnd() => attach(phase,meta,s,node,~1,seed)
  | ~GlyphLinkAt(tail) => attach(phase,meta,s,node,tail,seed)
  | ~GlyphLinkBad() => GlyphRunEdited(GlyphRun(phase,meta,s),GlyphNode(),~1)
fun room {n:nat}(phase: GlyphRunPhase(0),meta: GlyphRunMeta,s: GlyphStorage(n),seed: GlyphSeed): GlyphRunEdit(0) = let
  val used=airlock_int(meta.used) val count=glyph_storage_count(s)
in if used < 0 then let val ()=println! ("event=glyph_run_append status=rejected reason=negative_used")
  in GlyphRunEdited(GlyphRun(phase,meta,s),GlyphNode(),~1) end
  else if used < count then linked(phase,meta,s,used,seed) else GlyphRunEdited(GlyphRun(phase,meta,s),GlyphCapacity(),~1) end
implement glyph_run_append(run,seed) = let val+ ~GlyphRun(phase,meta,s)=run in
  if not(glyph_run_glyph(meta,seed.glyph)) then GlyphRunEdited(GlyphRun(phase,meta,s),GlyphDomain(),~1)
  else if not(glyph_run_seed(meta,seed)) then GlyphRunEdited(GlyphRun(phase,meta,s),GlyphSource(),~1)
  else room(phase,meta,s,seed) end
