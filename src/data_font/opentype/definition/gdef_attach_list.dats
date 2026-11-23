#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef GDEF_ATTACH_PARSE_BUFFER_INITIAL_BYTES = 1

staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"
staload "data_font/opentype/definition/gdef_attach.sats"

fun covered(b: !Buf,s: OtSpan,child: OtChild,glyphs: int): OtCoverageRead = case+ child.kind of
  | ChildMissing() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildPresent() => ot_coverage_parse(b,child.span,glyphs)

(* Descriptor index < count holds from the loop invariant index + n = count. *)
fun attach_point {c,count,i,n:nat | i+n == count; 24*count <= c} .<n>. (n: int(n),b: !Buf,s: OtSpan,
  output: !BufN(c),total: int(count),index: int(i),glyphs: int): Option_vt(OtError) =
  if n = 0 then None_vt() else let
    val relative=ot_u16(b,s,iadd(4,imul(index,2)))
    val child=ot_optional_child(s,relative,iadd(4,imul(n,2)))
  in case+ child.kind of
    | ChildMissing() => Some_vt(ot_error(OtBounds(),s))
    | ChildInvalid() => Some_vt(ot_error(OtBounds(),s))
    | ChildPresent() => let
      val pointspan=child.span
      val count=ot_u16(b,pointspan,0)
    in if not(ot_rows_fit(pointspan,2,count,2)) then Some_vt(ot_error(OtBounds(),pointspan))
      else let
        val ()=bufn_set32(output,6*index,pointspan.offset)
        val ()=bufn_set32(output,6*index+1,pointspan.length)
        val ()=bufn_set32(output,6*index+2,count)
      in attach_point(n-1,b,s,output,total,index+1,glyphs) end end end

(* Storage for n descriptors; one spare byte keeps an empty table allocated. *)
fun descriptor_store {n:nat}(n: int(n)): [c:nat | 24*n <= c] BufN(c) =
  if n = 0 then bufn_make(1) else bufn_make(24*n)

(* The count is a uint16 read; a negative one means the reader failed, so the table is rejected visibly. *)
fun compile {r:int | r >= ~1}(b: !Buf,s: OtSpan,count: int(r),glyphs: int,c: OtCoverageInfo): GdefAttachRead =
  if count < 0 then let
    val ()=println!("event=gdef_attach status=rejected reason=negative_count")
  in GdefAttachRejected(ot_error(OtBounds(),s)) end
  else let
    val output=descriptor_store(count)
    val errors=attach_point(count,b,s,output,count,0,glyphs)
  in case+ errors of
    | ~None_vt() => GdefAttachAccepted(GdefAttachList(output,count,c))
    | ~Some_vt(e) => let val ()=bufn_free(output) in GdefAttachRejected(e) end end

fun parse_present(b: !Buf,s: OtSpan,glyphs: int): GdefAttachRead =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,4) then GdefAttachRejected(ot_error(OtBounds(),s))
  else let
    val count=ot_u16(b,s,2)
  in if not(ot_rows_fit(s,4,count,4)) then GdefAttachRejected(ot_error(OtBounds(),s))
    else case+ covered(b,s,ot_optional_child(s,ot_u16(b,s,0),iadd(4,imul(count,4))),glyphs) of
      | ~CoverageRejected(e) => GdefAttachRejected(e)
      | ~CoverageAccepted(c) => compile(b,s,count,glyphs,c) end

implement gdef_attach_parse(b,h,glyphs) =
  if not(ot_glyph_domain_valid(glyphs)) then GdefAttachRejected(ot_error(OtGlyphDomain(),h.span)) else
    case+ h.attach.kind of
    | ChildMissing() => GdefAttachAccepted(GdefAttachList(bufn_make(GDEF_ATTACH_PARSE_BUFFER_INITIAL_BYTES),0,
        @{span= @{offset=0,length=0},encoding=OtList(),count=0,total=0}))
    | ChildInvalid() => GdefAttachRejected(ot_error(OtBounds(),h.span))
    | ChildPresent() => parse_present(b,h.attach.span,glyphs)

implement gdef_attach_count(attach) = let val+ GdefAttachList(descriptors,count,c)=attach in count end

fun point_at {c,n,i:nat | i < n; 24*n <= c}(descriptors: !BufN(c),count: int(n),index: int(i)): GdefAttachPoint = let val at=6*index in
  @{span= @{offset=bufn_get32(descriptors,at),length=bufn_get32(descriptors,at+1)},
    count=bufn_get32(descriptors,at+2)} end

fun empty_point(): GdefAttachPoint = @{span= @{offset=0,length=0},count=0}
implement gdef_attach_point(b,attach,glyph) = let
  val+ GdefAttachList(descriptors,count,c)=attach
  val found=ot_coverage_index(b,c,glyph)
(* The coverage was built over exactly count glyphs, so validated input never reaches the logged fallbacks. *)
in if not(found.found) then empty_point() else let val i=airlock_int(found.index) in
  if i < 0 then let val ()=println!("event=gdef_attach status=rejected reason=index_negative") in empty_point() end
  else if i >= count then let val ()=println!("event=gdef_attach status=rejected reason=index_outside_table") in empty_point() end
  else point_at(descriptors,count,i) end end

implement gdef_attach_dispose(attach) = let val+ ~GdefAttachList(descriptors,count,c)=attach
in bufn_free(descriptors) end
