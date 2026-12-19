#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

fn empty{m:nat}():<> GsubSingleInfoOf(m) =
    @{
        span = @{offset = 0, length = 0},
        head = 0,
        coverage = ot_coverage_vacant{m}(),
        encoding = GsubArray(),
        delta = 0,
        count = 0,
        glyphs = 0
    }

implement ot_single_tables_make{m}{n}(count) = let
    val rows = mem_array_make_elt<GsubSingleInfoOf(m)>(g1int2uint_int_size(count), empty{m}())
in
    OtSingleTables(rows, count, 0)
end

implement ot_single_tables_append{m,n,i}(tables, info) = let
    val+ ~OtSingleTables(rows, count, filled) = tables
    val () = arrayptr_set_at<GsubSingleInfoOf(m)>(rows, g1int2uint_int_size(filled), info)
in
    OtSingleTables(rows, count, filled + 1)
end

implement ot_single_tables_count(tables) = let
    val+ OtSingleTables(rows, count, filled) = tables
in
    count
end

implement ot_single_tables_get{m,n,k}(tables, index) = let
    val+ OtSingleTables(rows, count, filled) = tables
in
    arrayptr_get_at<GsubSingleInfoOf(m)>(rows, g1int2uint_int_size(index))
end

implement ot_single_tables_dispose(tables) = let
    val+ ~OtSingleTables(rows, count, filled) = tables
in
    mem_array_free(rows, i2sz(count))
end
