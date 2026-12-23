#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_marks.sats"

(* A set the table does not have holds no glyph. A lookup that names one never reaches this query: its parse
   rejects it (ot_lookup_dependencies, OtReference), and so does every pass over a run before its first
   glyph (glyph_pass_domain_check, glyph_position_filter_check, glyph_neighbor_check). *)
implement gdef_mark_contains_n{nb,m}(b, sets, index, gid) =
    case+ sets of
    | GdefNoMarks(len) => false
    | GdefEmptyMarks(len) => false
    | GdefMarkSets(descriptors, count, len) =>
        if index >= count then
            false
        else let
            val coverage =
                arrayptr_get_at<OtCoverageBound(m)>(descriptors, g1int2uint_int_size(index))
            val result = ot_coverage_index_bound_at{nb,m}(b, coverage, gid)
        in
            result.found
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
