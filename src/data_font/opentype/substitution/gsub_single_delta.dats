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
fun bad_cover(): bool = let
  val ()=println!("event=gsub_delta status=rejected reason=coverage_outside_image") in false end
(* The glyph rows lie inside the coverage span (4 + 2*count <= length): each is a proven read. *)
fun list {nb,o,l,c,i,r:nat | o + l <= nb; 4 + 2*c <= l; i + r == c} .<r>.
  (r: int(r),b: !BufN(nb),s: OtSpanAt(o,l),count: int(c),delta: int,glyphs: int,i: int(i)): bool =
  if r = 0 then true else let
    val glyph=ot_u16n(b,s,4+2*i)
  in if ige(gsub_delta_add(glyph,delta),glyphs) then false
    else list(r-1,b,s,count,delta,glyphs,i+1) end
fun ranges {nb,o,l,c,i,r:nat | o + l <= nb; 4 + 6*c <= l; i + r == c} .<r>.
  (r: int(r),b: !BufN(nb),s: OtSpanAt(o,l),count: int(c),delta: int,glyphs: int,i: int(i)): bool =
  if r = 0 then true else let
    val row=ot_range_n(b,s,i)
    val first=gsub_delta_add(row.first,delta)
    val width=iadd(isub(row.last,row.first),1)
  in if ige(first,glyphs) orelse igt(width,isub(glyphs,first)) then false
    else ranges(r-1,b,s,count,delta,glyphs,i+1) end
(* A wrapped covered range necessarily contains glyph 65535, which cannot
   exist when maxp.numGlyphs itself is uint16. Lists may jump past that hole. *)
fun valid_in {nb:nat}(b: !BufN(nb),c: OtCoverageInfo,delta: int,glyphs: int): bool = let
  val s=ot_span_lift(c.span)
in case+ nat_ix(c.count) of
  | ~None_vt() => let val ()=println!("event=gsub_delta status=rejected reason=negative_count") in false end
  | ~Some_vt(n) => if not(ot_span_in(bufn_len(b),s)) then bad_cover() else
    (case+ c.encoding of
    | OtList() => if 4 + 2*n <= s.length then list(n,b,s,n,delta,glyphs,0) else bad_cover()
    | OtRanges() => if 4 + 6*n <= s.length then ranges(n,b,s,n,delta,glyphs,0) else bad_cover()) end
implement gsub_delta_valid(b,c,delta,glyphs) = valid_in(b,c,delta,glyphs)
