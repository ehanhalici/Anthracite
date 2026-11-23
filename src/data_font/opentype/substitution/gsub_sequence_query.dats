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
implement gsub_sequences_query_info(b,info,glyph) = let
  val index=ot_coverage_index(b,info.coverage,glyph)
in if not(index.found) then @{matched=false,span= @{offset=0,length=0},count=0}
  else let val child=gsub_sequence_child(b,info,index.index)
    val count=airlock_int(ot_u16(b,child.span,0)) in
    (* A validated table never reaches the negative branch; it is a logged defensive miss. *)
    if count < 0 then let val ()=println!("event=sequence_query status=rejected reason=negative_count")
      in @{matched=false,span= @{offset=0,length=0},count=0} end
    else @{matched=true,span=child.span,count=count} end end
implement gsub_sequences_query(b,table,glyph) = let val+ GsubSequences(info)=table in
  gsub_sequences_query_info(b,info,glyph) end
implement gsub_sequence_glyph(b,view,index) = ot_u16(b,view.span,iadd(2,imul(index,2)))
(* The 1-based choice is below or at the count of the opened view; its glyph is choice-1. *)
implement gsub_alternate_select_info(b,info,glyph,choice) = let
  val view=gsub_sequences_query_info(b,info,glyph)
  val v=view and c=airlock_int(choice)
in if not(v.matched) then @{matched=false,glyph=glyph}
  else if c < 1 then @{matched=false,glyph=glyph}
  else if c > v.count then @{matched=false,glyph=glyph}
  else @{matched=true,glyph=gsub_sequence_glyph(b,v,c-1)} end
implement gsub_alternate_select(b,table,glyph,choice) = let val+ GsubSequences(info)=table in
  gsub_alternate_select_info(b,info,glyph,choice) end
implement gsub_sequences_dispose(table) = let val+ ~GsubSequences(info)=table in () end
