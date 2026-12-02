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
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

implement ot_cov_cache_make{m}{n}(count) = let
    val rows =
        mem_array_make_elt<OtCoverageBound(m)>(g1int2uint_int_size(count), ot_coverage_vacant{m}())
in
    OtCoverageCache(rows, count, 0)
end

implement ot_cov_cache_append{m,n,i}(cache, info) = let
    val+ ~OtCoverageCache(rows, count, filled) = cache
    val () = arrayptr_set_at<OtCoverageBound(m)>(rows, g1int2uint_int_size(filled), info)
in
    OtCoverageCache(rows, count, filled + 1)
end

implement ot_cov_cache_count(cache) = let
    val+ OtCoverageCache(rows, count, filled) = cache
in
    count
end

implement ot_cov_cache_filled(cache) = let
    val+ OtCoverageCache(rows, count, filled) = cache
in
    filled
end

implement ot_cov_cache_get{m,n,i}(cache, index) = let
    val+ OtCoverageCache(rows, count, filled) = cache
in
    arrayptr_get_at<OtCoverageBound(m)>(rows, g1int2uint_int_size(index))
end

implement ot_cov_cache_dispose(cache) = let
    val+ ~OtCoverageCache(rows, count, filled) = cache
in
    mem_array_free(rows, i2sz(count))
end
