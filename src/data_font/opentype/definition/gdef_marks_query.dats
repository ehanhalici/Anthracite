#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_marks.sats"

(* A caller-supplied set index: out of range answers false (documented miss), logged. *)
fn outside_table(i: int):<1> bool =
    if i < 0 then let
        val () = println!("event=gdef_marks status=rejected reason=set_index_negative")
    in
        false
    end else let
        val () = println!("event=gdef_marks status=rejected reason=set_index_outside_table")
    in
        false
    end

implement gdef_mark_contains_n{nb,m}(b, sets, index, gid) =
    case+ sets of
    | GdefNoMarks(len) => false
    | GdefEmptyMarks(len) => outside_table(index)
    | GdefMarkSets(descriptors, count, len) => let
            (* The one place the caller's plain set index becomes an index: it is compared with 0 and
               with the count before the read. *)
            val i = airlock_int(index)
        in
            if i < 0 then
                outside_table(index)
            else if i >= count then
                outside_table(index)
            else let
                val coverage =
                    arrayptr_get_at<OtCoverageBound(m)>(descriptors, g1int2uint_int_size(i))
                val result = ot_coverage_index_bound{nb,m}(b, coverage, gid)
            in
                result.found
            end
        end

implement gdef_mark_image(sets) =
    case+ sets of
    | GdefNoMarks(len) => len
    | GdefEmptyMarks(len) => len
    | GdefMarkSets(descriptors, count, len) => len

implement gdef_mark_set_count(sets) =
    case+ sets of
    | GdefNoMarks(len) => 0
    | GdefEmptyMarks(len) => 0
    | GdefMarkSets(descriptors, count, len) => count

implement gdef_marks_dispose(sets) =
    case+ sets of
    | ~GdefNoMarks(len) => ()
    | ~GdefEmptyMarks(len) => ()
    | ~GdefMarkSets(descriptors, count, len) => mem_array_free(descriptors, i2sz(count))
