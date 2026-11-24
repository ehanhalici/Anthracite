#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
fun view_unbound(): GsubSequenceView = let
  val ()=println!("event=sequence_query status=rejected reason=sequence_outside_image") in
  @{matched=false,span= @{offset=0,length=0},count=0} end
fun view_at {n,o,l:nat | o + l <= n} (b: !BufN(n),span: OtSpan,s: OtSpanAt(o,l)): GsubSequenceView =
  if s.length < 2 then view_unbound() else let val count=ot_u16n(b,s,0) in
    @{matched=true,span=span,count=count} end
implement gsub_sequences_query_info_in(b,info,glyph) = let
  val index=ot_coverage_index_n(b,info.coverage,glyph)
in if not(index.found) then @{matched=false,span= @{offset=0,length=0},count=0}
  else let val child=gsub_sequence_child_in(b,info,index.index) val s=ot_span_lift(child.span) in
    if ot_span_in(bufn_len(b),s) then view_at(b,child.span,s) else view_unbound() end end
implement gsub_sequences_query_info(b,info,glyph) = let
  val () = buf_index_borrow(b)
  val r = gsub_sequences_query_info_in(b,info,glyph)
  val () = buf_unindex_borrow(b)
in r end
implement gsub_sequences_query(b,table,glyph) = let val+ GsubSequences(info)=table in
  gsub_sequences_query_info(b,info,glyph) end
fun glyph_unbound(): [r:nat | r <= 65535] int(r) = let
  val ()=println!("event=sequence_glyph status=rejected reason=glyph_outside_image") in 0 end
(* The glyph lies inside the sequence (2 + 2*(index+1) <= length) once the view is bound. *)
implement gsub_sequence_glyph_in(b,view,index) = let val s=ot_span_lift(view.span) in
  if not(ot_span_in(bufn_len(b),s)) then glyph_unbound()
  else if 2 + 2*(index+1) > s.length then glyph_unbound()
  else ot_u16n(b,s,2+2*index) end
implement gsub_sequence_glyph(b,view,index) = let
  val () = buf_index_borrow(b)
  val r = gsub_sequence_glyph_in(b,view,index)
  val () = buf_unindex_borrow(b)
in r end
(* The 1-based choice is below or at the count of the opened view; its glyph is choice-1. *)
fun select_in {n:nat} (b: !BufN(n),info: GsubSequenceInfo,glyph: int,choice: int): GsubSingleResult = let
  val view=gsub_sequences_query_info_in(b,info,glyph)
  val v=view and c=airlock_int(choice)
in if not(v.matched) then @{matched=false,glyph=glyph}
  else if c < 1 then @{matched=false,glyph=glyph}
  else if c > v.count then @{matched=false,glyph=glyph}
  else @{matched=true,glyph=gsub_sequence_glyph_in(b,v,c-1)} end
implement gsub_alternate_select_info(b,info,glyph,choice) = let
  val () = buf_index_borrow(b)
  val r = select_in(b,info,glyph,choice)
  val () = buf_unindex_borrow(b)
in r end
implement gsub_alternate_select(b,table,glyph,choice) = let val+ GsubSequences(info)=table in
  gsub_alternate_select_info(b,info,glyph,choice) end
implement gsub_sequences_dispose(table) = let val+ ~GsubSequences(info)=table in () end
