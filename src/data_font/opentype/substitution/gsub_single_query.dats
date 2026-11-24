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
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"
fun output_unbound(glyph: int): int = let
  val ()=println!("event=gsub_single status=rejected reason=glyph_outside_image") in glyph end
(* The glyph array lies inside the table's span (validated at the parse); the descriptor is bound
   to the image once per query, one that is not is logged and leaves the glyph unchanged. *)
fun output {n:nat}(b: !BufN(n),info: GsubSingleInfo,glyph: int,index: int): int = case+ info.encoding of
  | GsubDelta() => gsub_delta_add(glyph,info.delta)
  | GsubArray() => let val s=ot_span_lift(info.span) val i=airlock_int(index) in
    if not(ot_span_in(bufn_len(b),s)) then output_unbound(glyph)
    else if i < 0 then output_unbound(glyph)
    else if i > 65535 then output_unbound(glyph)
    else if 6 + 2*i + 2 > s.length then output_unbound(glyph)
    else ot_u16n(b,s,6+2*i) end
implement gsub_single_query_info_in(b,info,glyph) = let
  val found=ot_coverage_index_n(b,info.coverage,glyph)
in if found.found then @{matched=true,glyph=output(b,info,glyph,found.index)}
  else @{matched=false,glyph=glyph} end
implement gsub_single_query_info(b,info,glyph) = let
  val () = buf_index_borrow(b)
  val r = gsub_single_query_info_in(b,info,glyph)
  val () = buf_unindex_borrow(b)
in r end
implement gsub_single_query(b,table,glyph) = let val+ GsubSingle(info)=table in
  gsub_single_query_info(b,info,glyph) end
implement gsub_single_dispose(table) = let val+ ~GsubSingle(info)=table in () end
