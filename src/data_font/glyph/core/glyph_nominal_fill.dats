#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/grapheme/grapheme.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_nominal_work.sats"
fun following{n,k,i:nat | i+k <= n; 1 <= k}(left: int(k),index: int(i)): GlyphLink(n) = if left = 1 then ~1 else index+1
fun fill{n,k,i:nat | i+k <= n} .<k>. (left: int(k),b: !Buf,info: SfntInfo,db: !UnicodeDb,text: !ScalarText,s: !GlyphStorage(n),
  mask: uint,state: GraphemeState,cluster: int,index: int(i)): void = if left = 0 then () else let
    val cp=scalar_value(text,index) and start=scalar_start(text,index)
    val step=grapheme_step(db,state,cp)
    val current=if step.boundary then start else cluster
    val seed: GlyphSeed= @{glyph=sfnt_map(b,info,cp),scalar=cp,sourceStart=start,
      sourceEnd=scalar_end(text,index),cluster=current,mask=mask}
    val ()=glyph_run_initial(s,index,glyph_run_seed_core(seed),index-1,following{n,k,i}(left,index))
  in fill(left-1,b,info,db,text,s,mask,step.state,current,index+1) end
implement glyph_nominal_fill(face,db,text,s,mask,count) = let val+ SfntFace(b,info)=face
in glyph_nominal_fill_bytes(b,info,db,text,s,mask,count) end
(* False when count rows do not fit the storage; nothing is written then. *)
implement glyph_nominal_fill_bytes(b,info,db,text,s,mask,count) = let val rows=airlock_nat(count) in
  if rows <= glyph_storage_count(s) then let
    val ()=fill(rows,b,info,db,text,s,mask,grapheme_initial(),0,0) in true end else false end
