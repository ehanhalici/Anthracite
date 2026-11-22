#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_mark_storage.sats"
fun encoding_code(encoding: OtEncoding): int = case+ encoding of
  | OtList() => 1 | OtRanges() => 2
(* Invariant: the code was written by encoding_code in this module (1 or 2), not read from the font. *)
fun descriptor_exhausted(): OtEncoding = anth_die_box()
fun encoding_of(code: int): OtEncoding = case+ code of
  | 1 => OtList() | 2 => OtRanges() | _ => descriptor_exhausted()

implement gdef_mark_descriptor_put(b,count,index,c) = let val at=5*index in
  bufn_set32(b,at,c.span.offset); bufn_set32(b,at+1,c.span.length);
  bufn_set32(b,at+2,encoding_code(c.encoding)); bufn_set32(b,at+3,c.count);
  bufn_set32(b,at+4,c.total) end

implement gdef_mark_descriptor_get(b,count,index) = let val at=5*index in
  @{span= @{offset=bufn_get32(b,at),length=bufn_get32(b,at+1)},
    encoding=encoding_of(bufn_get32(b,at+2)),
    count=bufn_get32(b,at+3),total=bufn_get32(b,at+4)} end
