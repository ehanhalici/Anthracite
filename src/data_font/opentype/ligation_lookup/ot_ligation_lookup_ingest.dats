#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
fun payload{nb:nat}(b: !BufN(nb),h: OtLookupInfo(1),glyphs: int,i: int): GsubLigaturesRead = let
  val child=ot_lookup_subtable_child_in(b,h.span,ot_lookup_header_floor(h),i)
in case+ child.kind of | ChildMissing() => LigaturesRejected(ot_error(OtBounds(),h.span))
  | ChildInvalid() => LigaturesRejected(ot_error(OtBounds(),h.span))
  | ChildPresent() => ot_ligation_payload_in(b,child.span,glyphs,h.action) end
fun append{n,i:nat | i < n}(info: GsubLigatureInfo,t: OtLigationTables(n,i),maximum: &int >> _): OtLigationTables(n,i+1) = let
  val ()=maximum := imax(maximum,info.maximum)
in ot_ligation_tables_append(t,info) end
fun read{nb:nat}{n,i:nat | i <= n} .<n-i>. (b: !BufN(nb),h: OtLookupInfo(1),glyphs: int,t: OtLigationTables(n,i),
  remaining: &int >> _,maximum: &int >> _): OtLigationTablesRead = let val+ OtLigationTables(rows,count,filled)=t
in if filled = count then LigationTablesAccepted(t) else case+ payload(b,h,glyphs,filled) of
  | ~LigaturesRejected(e) => let val ()=ot_ligation_tables_dispose(t) in LigationTablesRejected(e) end
  | ~LigaturesAccepted(table) => let val+ ~GsubLigatures(info)=table in
    if ot_ligation_charge_in(b,info,remaining) then read(b,h,glyphs,append(info,t,maximum),remaining,maximum)
    else let val ()=ot_ligation_tables_dispose(t) in LigationTablesRejected(ot_error(OtCapacity(),h.span)) end end end
(* The lookup header validated the subtable count; a negative one is rejected visibly. *)
implement ot_ligation_tables_read_in(b,h,glyphs,maximum) = let var remaining: int=OT_WORK_BUDGET
in case+ nat_ix(h.count) of
  | ~Some_vt(n) => read(b,h,glyphs,ot_ligation_tables_make(n),remaining,maximum)
  | ~None_vt() => let val ()=println!("event=ligation_lookup_ingest status=rejected reason=negative_count")
    in LigationTablesRejected(ot_error(OtBounds(),h.span)) end end
implement ot_ligation_tables_read(b,h,glyphs,maximum) = let
  val () = buf_index_borrow(b)
  val r = ot_ligation_tables_read_in(b,h,glyphs,maximum)
  val () = buf_unindex_borrow(b)
in r end
