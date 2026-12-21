#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
#include "foundation/arith_strict.hats"

fn sets
    {kind:int}
    {nb,m:nat | m <= nb}
    {n:pos}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w)
):<1> OtContextMatch(kind) = let
    val glyph = bufn_get32(input, start)
    val found = ot_coverage_index_bound_at{nb,m}(b, ot_cov_cache_get(cache, 0), glyph)
in
    if not(found.found) then
        ot_context_missing(domain)
    else
        case+ info.encoding of
        | ContextGlyphs() => ot_context_sets_match(
                b,
                info.span,
                info,
                domain,
                input,
                count,
                start,
                inputLimit,
                found.index,
                LiteralGlyph()
            )
        | ContextClasses() => ot_context_sets_match(
                b,
                info.span,
                info,
                domain,
                input,
                count,
                start,
                inputLimit,
                ot_classdef_value_bound_at{nb,m}(b, info.inputClass, glyph),
                LiteralClass()
            )
        | ContextCoverages() =>
            ot_context_direct_match(b, info, domain, cache, input, count, start, inputLimit)
end

fn encoded
    {kind:int}
    {nb,m:nat | m <= nb}
    {n:pos}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w)
):<1> OtContextMatch(kind) =
    case+ info.encoding of
    | ContextGlyphs() => sets(b, info, domain, cache, input, count, start, inputLimit)
    | ContextClasses() => sets(b, info, domain, cache, input, count, start, inputLimit)
    | ContextCoverages() =>
        ot_context_direct_match(b, info, domain, cache, input, count, start, inputLimit)

(* The window is typed by the caller (4 * count <= c); a start at or past the count is a no-match. The
   program was bound to the first m bytes of the image the caller reads (m <= nb). *)
fn matched_at
    {kind:int}
    {nb,m:nat | m <= nb}
    {n:pos}
    {c,k,s,w:nat | s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w)
):<1> OtContextMatch(kind) =
    if start >= count then
        ot_context_missing(domain)
    else
        encoded(b, info, domain, cache, input, count, start, inputLimit)

fn covered{nb,m:nat | m <= nb}{n,s:nat | s < n}(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    slot: int(s),
    glyph: natLte(65535)
):<1> bool = let
    val result = ot_coverage_index_bound_at{nb,m}(b, ot_cov_cache_get(cache, slot), glyph)
in
    result.found
end

(* Formats 1 and 2 test slot 0 against the first input glyph before anything else (sets); format 3
   tests the first input slot, which follows the backtrack slots (ot_context_direct_match). *)
fn opens{nb,m:nat | m <= nb}{n:pos}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    cache: !OtCoverageCache(m, n, n),
    glyph: natLte(65535)
):<1> bool = let
    val p = info.pattern
    val slot = p.backCount
    and inputCount = p.inputCount
in
    case+ info.encoding of
    | ContextGlyphs() => covered(b, cache, 0, glyph)
    | ContextClasses() => covered(b, cache, 0, glyph)
    | ContextCoverages() =>
        if inputCount = 0 then
            true
        else if slot < ot_cov_cache_count(cache) then
            covered(b, cache, slot, glyph)
        else
            true
end

implement ot_context_match_bounded_at{kind}{n,m,c}{k,s,w}(
    b,
    program,
    input,
    count,
    start,
    inputLimit
) = let
    val+ OtContextProgramAt(info0, domain, cache) = program
    var info: OtContextInfoOf(m) = info0
in
    matched_at(b, info, domain, cache, input, count, start, inputLimit)
end

implement ot_context_may_start_at{kind}{n,m}(b, program, glyph) = let
    val+ OtContextProgramAt(info0, domain, cache) = program
    var info: OtContextInfoOf(m) = info0
in
    opens(b, info, cache, glyph)
end
