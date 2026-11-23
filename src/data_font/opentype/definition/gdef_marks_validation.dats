#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/opentype/definition/gdef_mark_storage.sats"

fun coverage(b: !Buf,s: OtSpan,index: int,count: int,glyphs: int): OtCoverageRead = let
  val relative=ot_u32(b,s,iadd(4,imul(index,4)))
  val child=ot_optional_child(s,relative,iadd(4,imul(count,4)))
in case+ child.kind of
  | ChildMissing() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildPresent() => ot_coverage_parse(b,child.span,glyphs) end

(* Descriptor index < n holds from the loop invariant index + left = n. *)
fun descriptors {c,n,i,r:nat | i+r == n; 20*n <= c} .<r>. (r: int(r),b: !Buf,s: OtSpan,output: !BufN(c),
  count: int(n),index: int(i),glyphs: int): Option_vt(OtError) =
  if r = 0 then None_vt() else case+ coverage(b,s,index,count,glyphs) of
  | ~CoverageRejected(e) => Some_vt(e)
  | ~CoverageAccepted(c) => let val ()=gdef_mark_descriptor_put(output,count,index,c) in
    descriptors(r-1,b,s,output,count,index+1,glyphs) end

(* Storage for n descriptors; one spare byte keeps an empty table allocated. *)
fun descriptor_store {n:nat}(n: int(n)): [c:nat | 20*n <= c] BufN(c) =
  if n = 0 then bufn_make(1) else bufn_make(20*n)

(* The count is a uint16 read; a negative one means the reader failed, so the table is rejected visibly. *)
fun compile_sets {r:int | r >= ~1}(b: !Buf,s: OtSpan,count: int(r),glyphs: int): GdefMarksRead =
  if count < 0 then let
    val ()=println!("event=gdef_marks status=rejected reason=negative_count")
  in GdefMarksRejected(ot_error(OtBounds(),s)) end
  else let
    val output=descriptor_store(count)
    val errors=descriptors(count,b,s,output,count,0,glyphs)
  in case+ errors of
    | ~None_vt() => GdefMarksAccepted(GdefMarkSets(output,count))
    | ~Some_vt(e) => let val ()=bufn_free(output) in GdefMarksRejected(e) end end

fun parse_present(b: !Buf,s: OtSpan,glyphs: int): GdefMarksRead =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,4) then GdefMarksRejected(ot_error(OtBounds(),s))
  else if ine(ot_u16(b,s,0),1) then GdefMarksRejected(ot_error(OtFormat(),s)) else let
    val count=ot_u16(b,s,2)
  in if not(ot_rows_fit(s,4,count,4)) then GdefMarksRejected(ot_error(OtBounds(),s))
    else compile_sets(b,s,count,glyphs) end

implement gdef_marks_parse(b,h,glyphs) =
  if not(ot_glyph_domain_valid(glyphs)) then GdefMarksRejected(ot_error(OtGlyphDomain(),h.span)) else
    case+ h.markSets.kind of
    | ChildMissing() => GdefMarksAccepted(GdefNoMarks())
    | ChildInvalid() => GdefMarksRejected(ot_error(OtBounds(),h.span))
    | ChildPresent() => parse_present(b,h.markSets.span,glyphs)
