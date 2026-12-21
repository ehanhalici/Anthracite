#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

fn empty{m:nat}(image: int(m)):<> GsubSequenceInfoOf(m) =
    @{
        image = image,
        span = @{offset = 0, length = 0},
        head = 0,
        coverage = ot_coverage_vacant{m}(),
        count = 0,
        glyphs = 1
    }

implement ot_sequence_tables_make{m}{n}(image, count) = let
    val rows =
        mem_array_make_elt<GsubSequenceInfoOf(m)>(g1int2uint_int_size(count), empty{m}(image))
in
    OtSequenceTables(rows, count, 0)
end

implement ot_sequence_tables_append{m,n,i}(t, info) = let
    val+ ~OtSequenceTables(rows, count, filled) = t
    val () = arrayptr_set_at<GsubSequenceInfoOf(m)>(rows, g1int2uint_int_size(filled), info)
in
    OtSequenceTables(rows, count, filled + 1)
end

implement ot_sequence_tables_count(t) = let
    val+ OtSequenceTables(rows, count, filled) = t
in
    count
end

implement ot_sequence_tables_get{m,n,k}(t, index) = let
    val+ OtSequenceTables(rows, count, filled) = t
in
    arrayptr_get_at<GsubSequenceInfoOf(m)>(rows, g1int2uint_int_size(index))
end

implement ot_sequence_tables_dispose(t) = let
    val+ ~OtSequenceTables(rows, count, filled) = t
in
    mem_array_free(rows, i2sz(count))
end
