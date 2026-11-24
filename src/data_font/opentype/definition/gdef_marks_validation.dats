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

staload "data_font/opentype/definition/gdef_header.sats"

(* The set offsets lie inside the span (4 + 4*count <= length): each is a proven read. *)
fun coverage {n,o,l,c,i:nat | o + l <= n; 4 + 4*c <= l; i < c}
  (b: !BufN(n),s: OtSpanAt(o,l),index: int(i),count: int(c),glyphs: int): OtCoverageRead = let
  val child=ot_child_n{n,o,l}(s,ot_u32n(b,s,4+4*index),4+4*count)
in case+ child.kind of
  | ChildMissing() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildPresent() => ot_coverage_parse_n(b,child.span,glyphs) end

fun descriptors {n,o,l:nat | o + l <= n}{c,k,i:nat | 4 + 4*k <= l; i <= k; 20*k <= c} .<k-i>.
  (b: !BufN(n),s: OtSpanAt(o,l),output: !BufN(c),count: int(k),index: int(i),glyphs: int): Option_vt(OtError) =
  if index >= count then None_vt() else case+ coverage(b,s,index,count,glyphs) of
  | ~CoverageRejected(e) => Some_vt(e)
  | ~CoverageAccepted(c) => let val ()=gdef_mark_descriptor_put(output,count,index,c) in
    descriptors(b,s,output,count,index+1,glyphs) end

(* Storage for n descriptors; one spare byte keeps an empty table allocated. *)
fun descriptor_store {n:nat}(n: int(n)): [c:nat | 20*n <= c] BufN(c) =
  if n = 0 then bufn_make(1) else bufn_make(20*n)

fun compile_sets {n,o,l,k:nat | o + l <= n; 4 + 4*k <= l} (b: !BufN(n),s: OtSpanAt(o,l),count: int(k),glyphs: int): GdefMarksRead = let
  val output=descriptor_store(count)
  val errors=descriptors(b,s,output,count,0,glyphs)
in case+ errors of
  | ~None_vt() => GdefMarksAccepted(GdefMarkSets(output,count))
  | ~Some_vt(e) => let val ()=bufn_free(output) in GdefMarksRejected(e) end end

fun parse_present {n,o,l:nat | o + l <= n} (b: !BufN(n),s: OtSpanAt(o,l),glyphs: int): GdefMarksRead =
  if s.length < 4 then GdefMarksRejected(ot_error(OtBounds(),s))
  else if ot_u16n(b,s,0) != 1 then GdefMarksRejected(ot_error(OtFormat(),s)) else let
    val count=ot_u16n(b,s,2)
  in if 4 + 4*count > s.length then GdefMarksRejected(ot_error(OtBounds(),s))
    else compile_sets(b,s,count,glyphs) end

implement gdef_marks_parse_n(b,h,glyphs) =
  if not(ot_glyph_domain_valid(glyphs)) then GdefMarksRejected(ot_error(OtGlyphDomain(),h.span)) else let
    val sets=h.markSets
  in case+ sets.kind of
    | ChildMissing() => GdefMarksAccepted(GdefNoMarks())
    | ChildInvalid() => GdefMarksRejected(ot_error(OtBounds(),h.span))
    | ChildPresent() => parse_present(b,sets.span,glyphs) end

fun parse_bound {n:nat} (b: !BufN(n),h: GdefHeaderInfo,glyphs: int): GdefMarksRead =
  if not(ot_glyph_domain_valid(glyphs)) then GdefMarksRejected(ot_error(OtGlyphDomain(),h.span))
  else case+ gdef_header_bind{n}(b,h) of
  | ~None_vt() => GdefMarksRejected(ot_error(OtBounds(),h.span))
  | ~Some_vt(bound) => gdef_marks_parse_n(b,bound,glyphs)
implement gdef_marks_parse(b,h,glyphs) = let
  val () = buf_index_borrow(b)
  val r = parse_bound(b,h,glyphs)
  val () = buf_unindex_borrow(b)
in r end
