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
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

fn empty{m:nat}(image: int(m)):<> GsubLigatureInfoOf(m) =
    @{
        image = image,
        span = @{offset = 0, length = 0},
        head = 0,
        coverage = ot_coverage_vacant{m}(),
        count = 0,
        glyphs = 1,
        maximum = 0
    }

implement ot_ligation_tables_make{m}{n}(image, n) = let
    val rows = mem_array_make_elt<GsubLigatureInfoOf(m)>(i2sz(n), empty{m}(image))
in
    OtLigationTables(rows, n, 0)
end

implement ot_ligation_tables_append{m,n,i}(t, info) = let
    val+ ~OtLigationTables(rows, n, i) = t
    val () = arrayptr_set_at<GsubLigatureInfoOf(m)>(rows, i2sz(i), info)
in
    OtLigationTables(rows, n, i + 1)
end

implement ot_ligation_tables_get{m,n,i,k}(t, index) = let
    val+ OtLigationTables(rows, n, i) = t
in
    arrayptr_get_at<GsubLigatureInfoOf(m)>(rows, i2sz(index))
end

implement ot_ligation_tables_dispose(t) = let
    val+ ~OtLigationTables(rows, n, i) = t
in
    mem_array_free(rows, i2sz(n))
end
