#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
fun multiple{n,i:nat | i <= n}{nb:nat} .<n-i>. (b: !BufN(nb),t: !OtSequenceTables(n,n),glyph: int,i: int(i)): GsubSequenceView =
  if i < ot_sequence_tables_count(t) then let
    val v=gsub_sequences_query_info_in(b,ot_sequence_tables_get(t,i),glyph)
  in if v.matched then v else multiple(b,t,glyph,i+1) end
  else @{matched=false,span= @{offset=0,length=0},count=0}
fun alternate{n,i:nat | i <= n}{nb:nat} .<n-i>. (b: !BufN(nb),t: !OtSequenceTables(n,n),glyph: int,choice: int,i: int(i)): GsubSingleResult =
  if i < ot_sequence_tables_count(t) then let
    val v=gsub_alternate_select_info_in(b,ot_sequence_tables_get(t,i),glyph,choice)
  in if v.matched then v else alternate(b,t,glyph,choice,i+1) end
  else @{matched=false,glyph=glyph}
implement ot_multiple_lookup_query_n(b,lookup,glyph) = let val+ OtSequenceLookup(h,glyphs,t)=lookup in
  if ilt(glyph,0) orelse ige(glyph,glyphs) then @{matched=false,span= @{offset=0,length=0},count=0}
  else multiple(b,t,glyph,0) end
implement ot_alternate_lookup_query_n(b,lookup,glyph,choice) = let val+ OtSequenceLookup(h,glyphs,t)=lookup in
  if ilt(glyph,0) orelse ige(glyph,glyphs) orelse ile(choice,0) then @{matched=false,glyph=glyph}
  else alternate(b,t,glyph,choice,0) end
implement ot_multiple_lookup_query(b,lookup,glyph) = let
  val () = buf_index_borrow(b)
  val r = ot_multiple_lookup_query_n(b,lookup,glyph)
  val () = buf_unindex_borrow(b)
in r end
implement ot_alternate_lookup_query(b,lookup,glyph,choice) = let
  val () = buf_index_borrow(b)
  val r = ot_alternate_lookup_query_n(b,lookup,glyph,choice)
  val () = buf_unindex_borrow(b)
in r end
implement ot_sequence_lookup_header(t) = let val+ OtSequenceLookup(h,glyphs,tables)=t in h end
implement ot_sequence_lookup_glyphs(t) = let val+ OtSequenceLookup(h,glyphs,tables)=t in glyphs end
implement ot_sequence_lookup_dispose(t) = let val+ ~OtSequenceLookup(h,glyphs,tables)=t in ot_sequence_tables_dispose(tables) end
