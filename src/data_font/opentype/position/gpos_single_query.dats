#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
implement gpos_single_query_n(b,table,glyph) = let val+ GposSingle(info,cache)=table in
  case+ info.encoding of
  | PositionUniform() => let val c=ot_coverage_index_n(b,info.coverage,glyph) in
      if not(c.found) then @{matched=false,value=ot_value_zero()}
      else @{matched=true,value=ot_value_cache_get(cache,0)} end
  | PositionIndexed() => case+ ot_coverage_slot_n(b,info.coverage,glyph) of
    | @{found=false,at=_} => @{matched=false,value=ot_value_zero()}
    | @{found=true,at=i} => @{matched=true,value=ot_value_cache_get(cache,i)} end
implement gpos_single_query(b,table,glyph) = let
  val () = buf_index_borrow(b)
  val r = gpos_single_query_n(b,table,glyph)
  val () = buf_unindex_borrow(b)
in r end
implement gpos_single_dispose(table) = let val+ ~GposSingle(info,cache)=table in ot_value_cache_dispose(cache) end
implement gpos_single_glyphs(table) = let val+ GposSingle(info,cache)=table in info.glyphs end
