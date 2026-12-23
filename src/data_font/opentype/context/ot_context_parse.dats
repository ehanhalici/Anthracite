#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_work.sats"
staload "data_font/opentype/context/ot_context_header.sats"
#include "foundation/arith_strict.hats"

fn consume_bound{kind:int}{n:nat}(
    info: &OtContextInfoOf(n),
    domain: OtLayoutDomain(kind),
    fields: Buf,
    limits: OtContextLimits,
    result: OtCoverageCacheReadOf(n)
):<1> OtContextBoundRead(kind, n) = let
    val () = buf_free(fields)
in
    case+ result of
    | ~CoverageCacheBoundRejected(e) => ContextBoundRejected(e)
    | ~CoverageCacheBoundAccepted(cache) =>
        if ot_cov_cache_count(cache) > 0 then
            ContextBoundAccepted(OtContextProgramAt(info, domain, cache), limits)
        else let
            val () = ot_cov_cache_dispose(cache)
            val sets = info.sets
        in
            ContextBoundRejected(ot_error(OtReference(), sets.span))
        end
end

fn coverages_bound{kind:int}{n:nat}(
    b: !BufN(n),
    info: &OtContextInfoOf(n),
    domain: OtLayoutDomain(kind),
    limits: OtContextLimits
):<1> OtContextBoundRead(kind, n) = let
    var fields: Buf = ot_context_fields(info)
    val sets = info.sets
    val result = ot_cov_cache_read_n(b, sets.span, fields, info.floor, info.glyphs)
in
    consume_bound(info, domain, fields, limits, result)
end

fn validated_bound{kind:int}{n:nat}(
    b: !BufN(n),
    info: &OtContextInfoOf(n),
    domain: OtLayoutDomain(kind)
):<1> OtContextBoundRead(kind, n) = let
    var limits: OtContextLimits = @{back = 0, input = 0, look = 0}
in
    case+ ot_context_validate(b, info, domain, limits) of
    | ~Some_vt(e) => ContextBoundRejected(e)
    | ~None_vt() => coverages_bound(b, info, domain, limits)
end

fn parse_at{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
):<1> OtContextBoundRead(kind, n) =
    case+ ot_context_header_parse(b, s, glyphs, lookups, mode) of
    | ~ContextHeaderRejected(e) => ContextBoundRejected(e)
    | ~ContextHeaderAccepted(info0) => let
            var info: OtContextInfoOf(n) = info0
        in
            validated_bound(b, info, domain)
        end

implement ot_context_parse_bound{kind}{nb}(b, s0, glyphs, lookups, domain, mode) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, s, glyphs, lookups, domain, mode)
    else
        ContextBoundRejected(ot_error(OtBounds(), s0))
end
