#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef GDEF_CARETS_PARSE_BUFFER_INITIAL_BYTES = 1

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
fun lig_glyph {c,count,i,n:nat | i+n == count; 28*count <= c} .<n>. (n: int(n),b: !Buf,s: OtSpan,
  output: !BufN(c),total: int(count),index: int(i),glyphs: int): Option_vt(OtError) =
  if n = 0 then None_vt() else let
    val relative=ot_u32(b,s,iadd(4,imul(index,4)))
    val child=ot_optional_child(s,relative,iadd(4,imul(n,4)))
  in case+ child.kind of
    | ChildMissing() => Some_vt(ot_error(OtBounds(),s))
    | ChildInvalid() => Some_vt(ot_error(OtBounds(),s))
    | ChildPresent() => let
      val ligspan=child.span
      val count=ot_u16(b,ligspan,0)
    in if not(ot_rows_fit(ligspan,2,count,2)) then Some_vt(ot_error(OtBounds(),ligspan))
      else let
        val ()=bufn_set32(output,7*index,ligspan.offset)
        val ()=bufn_set32(output,7*index+1,ligspan.length)
        val ()=bufn_set32(output,7*index+2,count)
      in lig_glyph(n-1,b,s,output,total,index+1,glyphs) end end end

(* Storage for n descriptors; one spare byte keeps an empty table allocated. *)
fun descriptor_store {n:nat}(n: int(n)): [c:nat | 28*n <= c] BufN(c) =
  if n = 0 then bufn_make(1) else bufn_make(28*n)

(* The count is a uint16 read; a negative one means the reader failed, so the table is rejected visibly. *)
fun compile {r:int | r >= ~1}(b: !Buf,s: OtSpan,count: int(r),glyphs: int,c: OtCoverageInfo): GdefLigCaretsRead =
  if count < 0 then let
    val ()=println!("event=gdef_carets status=rejected reason=negative_count")
  in GdefLigCaretsRejected(ot_error(OtBounds(),s)) end
  else let
    val output=descriptor_store(count)
    val errors=lig_glyph(count,b,s,output,count,0,glyphs)
  in case+ errors of
    | ~None_vt() => GdefLigCaretsAccepted(GdefLigCarets(output,count,c))
    | ~Some_vt(e) => let val ()=bufn_free(output) in GdefLigCaretsRejected(e) end end

fun parse_present(b: !Buf,s: OtSpan,glyphs: int): GdefLigCaretsRead =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,4) then GdefLigCaretsRejected(ot_error(OtBounds(),s))
  else let
    val count=ot_u16(b,s,2)
  in if not(ot_rows_fit(s,4,count,4)) then GdefLigCaretsRejected(ot_error(OtBounds(),s))
    else case+ covered(b,s,ot_optional_child(s,ot_u16(b,s,0),iadd(6,imul(count,4))),glyphs) of
      | ~CoverageRejected(e) => GdefLigCaretsRejected(e)
      | ~CoverageAccepted(c) => compile(b,s,count,glyphs,c) end

implement gdef_carets_parse(b,h,glyphs) =
  if not(ot_glyph_domain_valid(glyphs)) then GdefLigCaretsRejected(ot_error(OtGlyphDomain(),h.span)) else
    case+ h.carets.kind of
    | ChildMissing() => GdefLigCaretsAccepted(GdefLigCarets(bufn_make(GDEF_CARETS_PARSE_BUFFER_INITIAL_BYTES),0,
        @{span= @{offset=0,length=0},encoding=OtList(),count=0,total=0}))
    | ChildInvalid() => GdefLigCaretsRejected(ot_error(OtBounds(),h.span))
    | ChildPresent() => parse_present(b,h.carets.span,glyphs)

implement gdef_carets_count(carets) = let val+ GdefLigCarets(descriptors,count,c)=carets in count end

fun lig_at {c,n,i:nat | i < n; 28*n <= c}(descriptors: !BufN(c),count: int(n),index: int(i)): GdefLigGlyph = let val at=7*index in
  @{span= @{offset=bufn_get32(descriptors,at),length=bufn_get32(descriptors,at+1)},
    carets=bufn_get32(descriptors,at+2)} end

fun empty_lig(): GdefLigGlyph = @{span= @{offset=0,length=0},carets=0}
(* The coverage was built over exactly count glyphs, so validated input never reaches the logged fallbacks. *)
implement gdef_carets_ligature(b,carets,glyph) = let
  val+ GdefLigCarets(descriptors,count,c)=carets
  val found=ot_coverage_index(b,c,glyph)
in if not(found.found) then empty_lig() else let val i=airlock_int(found.index) in
  if i < 0 then let val ()=println!("event=gdef_carets status=rejected reason=index_negative") in empty_lig() end
  else if i >= count then let val ()=println!("event=gdef_carets status=rejected reason=index_outside_table") in empty_lig() end
  else lig_at(descriptors,count,i) end end

fun caret_signed16(raw: int): int = if ige(raw,WORD16_SIGN_BIT) then isub(raw,WORD16_MODULUS) else raw
fun empty_caret(): GdefCaretValue = @{kind=CaretInvalid(),value=0,device= @{offset=0,length=0}}
fun caret_value(b: !Buf,lig: GdefLigGlyph,index: int): GdefCaretValue =
  if ilt(index,0) orelse ige(index,lig.carets) then empty_caret() else let
    val relative=ot_u16(b,lig.span,iadd(2,imul(index,2)))
    val child=ot_optional_child(lig.span,relative,iadd(2,imul(lig.carets,2)))
  in case+ child.kind of
    | ChildMissing() => empty_caret() | ChildInvalid() => empty_caret()
    | ChildPresent() => let val s=child.span
      in if ilt(s.length,4) then empty_caret() else let val format=ot_u16(b,s,0)
      in case+ format of
        | 1 => @{kind=CaretCoordinate(),value=caret_signed16(ot_u16(b,s,2)),device= @{offset=0,length=0}}
        | 2 => @{kind=CaretContour(),value=ot_u16(b,s,2),device= @{offset=0,length=0}}
        | 3 => if ilt(s.length,6) then empty_caret() else let val relative=ot_u16(b,s,4)
          in if ilt(relative,0) orelse ige(relative,s.length) then empty_caret() else
            @{kind=CaretDevice(),value=caret_signed16(ot_u16(b,s,2)),
              device= @{offset=iadd(s.offset,relative),length=isub(s.length,relative)}} end
        | _ => empty_caret() end end end

implement gdef_caret_value(b,carets,lig,index) = caret_value(b,lig,index)

implement gdef_carets_dispose(carets) = let val+ ~GdefLigCarets(descriptors,count,c)=carets
in bufn_free(descriptors) end
