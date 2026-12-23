#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/substitution/gsub_reverse_work.sats"

fn validated{nb:nat}{back,look,c:nat}{n:nat}(
    font: !BufN(nb),
    info: GsubReverseInfoAt(nb, back, look, c),
    cache: OtCoverageCache(nb, n, n)
):<1> GsubReverseBoundRead(nb) =
    if ot_cov_cache_count(cache) != info.back + info.look + 1 then let
        val () = ot_cov_cache_dispose(cache)
    in
        ReverseBoundRejected(ot_error(OtReference(), info.span))
    end else let
        val main = ot_cov_cache_get(cache, 0)
    in
        if main.total != info.count then let
            val () = ot_cov_cache_dispose(cache)
        in
            ReverseBoundRejected(ot_error(OtCoverageIndex(), info.span))
        end else
            ReverseBoundAccepted(GsubReverseAt(info, main, cache))
    end

fn consume{nb:nat}{back,look:nat}(
    font: !BufN(nb),
    info: GsubReverseInfoOf(nb, back, look),
    fields: Buf,
    result: OtCoverageCacheReadOf(nb)
):<1> GsubReverseBoundRead(nb) = let
    val () = buf_free(fields)
in
    case+ result of
    | ~CoverageCacheBoundRejected(e) => ReverseBoundRejected(e)
    | ~CoverageCacheBoundAccepted(cache) => validated(font, info, cache)
end

implement gsub_reverse_coverages{back,look}{nb}(font, info) = let
    var fields: Buf = gsub_reverse_fields{nb,back,look}(info)
    val floor = info.output + info.count * 2
    val result = ot_cov_cache_read_n(font, info.span, fields, floor, info.glyphs)
in
    consume(font, info, fields, result)
end
