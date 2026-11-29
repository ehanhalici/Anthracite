#include "share/atspre_staload.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"

fun unfinished{m:nat}(cache: !OtCoverageCache(m, 2, 1)): OtCoverageBound(m) =
    ot_cov_cache_get(cache, 0)
