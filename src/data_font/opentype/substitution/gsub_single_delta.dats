#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"
(* int16 delta arithmetic is modulo 65536, not a clamped/signed glyph ID. *)
fun delta_bad(): [r:int | r >= 0; r <= 65535] int(r) = let
  val ()=println!("event=gsub_delta status=rejected reason=remainder_outside_word16") in 0 end
(* The remainder keeps the dividend's sign; a negative one is brought into 0..65535 by one modulus. *)
implement gsub_delta_add(glyph,delta) = let
  val r=airlock_int(imod(iadd(glyph,iadd(delta,WORD16_MODULUS)),WORD16_MODULUS))
in if r < 0 then (if r > ~65536 then r+65536 else delta_bad())
  else if r < 65536 then r else delta_bad() end
fun list {n:nat} .<n>. (n: int(n),b: !Buf,c: OtCoverageInfo,delta: int,glyphs: int,i: int): bool =
  if n = 0 then true else let
    val glyph=ot_u16(b,c.span,iadd(4,imul(i,2)))
  in if ige(gsub_delta_add(glyph,delta),glyphs) then false
    else list(n-1,b,c,delta,glyphs,iadd(i,1)) end
fun ranges {n:nat} .<n>. (n: int(n),b: !Buf,c: OtCoverageInfo,delta: int,glyphs: int,i: int): bool =
  if n = 0 then true else let
    val row=ot_range(b,c.span,i)
    val first=gsub_delta_add(row.first,delta)
    val count=iadd(isub(row.last,row.first),1)
  in if ige(first,glyphs) orelse igt(count,isub(glyphs,first)) then false
    else ranges(n-1,b,c,delta,glyphs,iadd(i,1)) end
(* A wrapped covered range necessarily contains glyph 65535, which cannot
   exist when maxp.numGlyphs itself is uint16. Lists may jump past that hole. *)
implement gsub_delta_valid(b,c,delta,glyphs) = case+ nat_ix(c.count) of
  | ~None_vt() => let val ()=println!("event=gsub_delta status=rejected reason=negative_count") in false end
  | ~Some_vt(n) => (case+ c.encoding of
    | OtList() => list(n,b,c,delta,glyphs,0)
    | OtRanges() => ranges(n,b,c,delta,glyphs,0))
