#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/opentype/definition/gdef_mark_storage.sats"

implement gdef_mark_contains_n(b,sets,index,gid) = case+ sets of
  | GdefNoMarks() => false
  | GdefMarkSets(descriptors,count) =>
    (* A caller-supplied set index: out of range answers false (documented miss), logged. *)
    let val i=airlock_int(index) in
    if i < 0 then let val ()=println!("event=gdef_marks status=rejected reason=set_index_negative") in false end
    else if i >= count then let val ()=println!("event=gdef_marks status=rejected reason=set_index_outside_table") in false end else let
      val coverage=gdef_mark_descriptor_get(descriptors,count,i)
      val result=ot_coverage_index_n(b,coverage,gid)
    in result.found end end

implement gdef_mark_contains(b,sets,index,gid) = let
  val () = buf_index_borrow(b)
  val r = gdef_mark_contains_n(b,sets,index,gid)
  val () = buf_unindex_borrow(b)
in r end
implement gdef_mark_set_count(sets) = case+ sets of
  | GdefNoMarks() => 0 | GdefMarkSets(descriptors,count) => count
implement gdef_marks_dispose(sets) = case+ sets of
  | ~GdefNoMarks() => () | ~GdefMarkSets(descriptors,count) => bufn_free(descriptors)
