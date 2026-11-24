#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"
fun payload(b: !Buf,h: OtSingleHeader,glyphs: int,i: int): GsubSingleRead = let
  val child=ot_lookup_subtable_child(b,h.span,h.floor,i)
in case+ child.kind of
  | ChildMissing() => SingleRejected(ot_error(OtBounds(),h.span))
  | ChildInvalid() => SingleRejected(ot_error(OtBounds(),h.span))
  | ChildPresent() => ot_single_payload(b,child.span,h.envelope,glyphs) end
fun read{n,i:nat | i <= n} .<n-i>. (b: !Buf,h: OtSingleHeader,glyphs: int,t: OtSingleTables(n,i)): OtSingleTablesRead = let
  val+ OtSingleTables(rows,count,filled)=t
in if filled = count then SingleTablesAccepted(t) else case+ payload(b,h,glyphs,filled) of
  | ~SingleRejected(e) => let val ()=ot_single_tables_dispose(t) in SingleTablesRejected(e) end
  | ~SingleAccepted(single) => let val+ ~GsubSingle(info)=single in
    read(b,h,glyphs,ot_single_tables_append(t,info)) end end
(* The lookup header validated the subtable count; a negative one is rejected visibly. *)
implement ot_single_tables_read(b,h,glyphs) = case+ nat_ix(h.count) of
  | ~Some_vt(n) => read(b,h,glyphs,ot_single_tables_make(n))
  | ~None_vt() => let val ()=println!("event=single_lookup_ingest status=rejected reason=negative_count")
    in SingleTablesRejected(ot_error(OtBounds(),h.span)) end
