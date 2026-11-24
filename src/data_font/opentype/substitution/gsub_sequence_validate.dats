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
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
fun child_unbound(): OtChild = let
  val ()=println!("event=gsub_sequence status=rejected reason=offset_outside_image") in
  @{kind=ChildInvalid(),span= @{offset=0,length=0}} end
(* The offset words lie inside the span (6 + 2*index + 2 <= length) once the descriptor is bound. *)
implement gsub_sequence_child_in(b,info,index) = let
  val s=ot_span_lift(info.span) val i=airlock_int(index)
in if not(ot_span_in(bufn_len(b),s)) then child_unbound()
  else if i < 0 then child_unbound()
  else if i > 65535 then child_unbound()
  else if 6 + 2*i + 2 > s.length then child_unbound()
  else ot_optional_child(info.span,ot_u16n(b,s,6+2*i),iadd(6,imul(info.count,2))) end
implement gsub_sequence_child(b,info,index) = let
  val () = buf_index_borrow(b)
  val r = gsub_sequence_child_in(b,info,index)
  val () = buf_unindex_borrow(b)
in r end
fun count_valid{kind:int}(domain: GsubSequenceDomain(kind),count: int): bool = case+ domain of
  | GsubMultiple() => igt(count,0) | GsubAlternate() => true
fun sequence{kind:int}{n,o,l:nat | o + l <= n}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int,domain: GsubSequenceDomain(kind),
  remaining: &int >> _): Option_vt(OtError) =
  if s.length < 2 then Some_vt(ot_error(OtBounds(),s)) else let val count=ot_u16n(b,s,0) in
    if 2 + 2*count > s.length then Some_vt(ot_error(OtBounds(),s))
    else if not(count_valid(domain,count)) then Some_vt(ot_error(OtFormat(),s))
    else if not(ot_layout_charge(remaining,iadd(count,1))) then Some_vt(ot_error(OtCapacity(),s))
    else if not(ot_glyph_array_valid_n(b,s,2,count,glyphs)) then Some_vt(ot_error(OtGlyphDomain(),s))
    else None_vt() end
fun sequence_child {nb:nat}{kind:int} (b: !BufN(nb),child: OtChild,info: GsubSequenceInfo,domain: GsubSequenceDomain(kind),
  remaining: &int >> _): Option_vt(OtError) = let val s=ot_span_lift(child.span) in
  if ot_span_in(bufn_len(b),s) then sequence(b,s,info.glyphs,domain,remaining)
  else Some_vt(ot_error(OtBounds(),child.span)) end
fun sequences {nb,n:nat}{kind:int} .<n>. (n: int(n),b: !BufN(nb),info: GsubSequenceInfo,
  domain: GsubSequenceDomain(kind),remaining: &int >> _,index: int): Option_vt(OtError) =
  if n = 0 then None_vt() else let val child=gsub_sequence_child_in(b,info,index) in
    case+ child.kind of
    | ChildMissing() => Some_vt(ot_error(OtBounds(),info.span))
    | ChildInvalid() => Some_vt(ot_error(OtBounds(),info.span))
    | ChildPresent() => case+ sequence_child(b,child,info,domain,remaining) of
      | ~Some_vt(e) => Some_vt(e)
      | ~None_vt() => sequences(n-1,b,info,domain,remaining,iadd(index,1)) end
implement gsub_sequences_validate_in{n}{kind}(b,info,domain,remaining) =
  if not(ot_layout_charge(remaining,info.count)) then Some_vt(ot_error(OtCapacity(),info.span))
  else (* Once per table: the Option_vt cost of nat_ix is paid here, not per glyph. *)
    (case+ nat_ix(info.count) of
    | ~Some_vt(n) => sequences(n,b,info,domain,remaining,0)
    | ~None_vt() => let val ()=println!("event=sequence_validate status=rejected reason=negative_count")
      in Some_vt(ot_error(OtBounds(),info.span)) end)
implement gsub_sequences_validate(b,info,domain,remaining) = let
  val () = buf_index_borrow(b)
  val r = gsub_sequences_validate_in(b,info,domain,remaining)
  val () = buf_unindex_borrow(b)
in r end
