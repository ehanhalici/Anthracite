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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
#include "foundation/arith_strict.hats"

fun unbound{kind:int}(domain: OtLayoutDomain(kind)): OtContextMatch(kind) = let
    val () = println!("event=context_match status=rejected reason=program_image_shorter_than_table")
in
    ot_context_missing(domain)
end

fun sets{kind:int}{nb,m:nat | m <= nb}{n:pos}{c,k,s:nat | s < k; 4 * k <= c; c <= SZ_MAX}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int
): OtContextMatch(kind) = let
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

fun limited{kind:int}{nb,m:nat | m <= nb}{n:pos}{c,k,s:nat | s < k; 4 * k <= c; c <= SZ_MAX}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int
): OtContextMatch(kind) =
    if inputLimit < 0 orelse inputLimit > count - start then
        ot_context_missing(domain)
    else (
        case+ info.encoding of
        | ContextGlyphs() => sets(b, info, domain, cache, input, count, start, inputLimit)
        | ContextClasses() => sets(b, info, domain, cache, input, count, start, inputLimit)
        | ContextCoverages() =>
            ot_context_direct_match(b, info, domain, cache, input, count, start, inputLimit)
    )

(* How much of the window after start is the selected input: the caller's limit, or all of it. *)
datatype OtInputBound =
      BoundGiven
    | BoundRest

fun selected{k,s:nat | s < k}(bound: OtInputBound, given: int, count: int(k), start: int(s)): int =
    case+ bound of
    | BoundGiven() => given
    | BoundRest() => count - start

(* count and start are parsed once against the column: a window that does not fit it is a no-match.
   The caller's counts are plain ints (the frozen faces of the glyph pass hold the window as
   int(n) with 4*n <= c, which they do not pass on): lifted once here, then proven. The program
   was bound to the first m bytes of the image the caller reads (m <= nb). *)
fun matched_at{kind:int}{nb,c,m:nat | m <= nb}{n:pos}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int,
    start: int,
    bound: OtInputBound,
    inputLimit: int
): OtContextMatch(kind) = let
    val k = airlock_int(count)
    and s = airlock_int(start)
in
    if k < 0 then
        ot_context_missing(domain)
    else if s < 0 then
        ot_context_missing(domain)
    else if s >= k then
        ot_context_missing(domain)
    else if k <= bufn_capacity(input) / 4 then
        limited(b, info, domain, cache, input, k, s, selected(bound, inputLimit, k, s))
    else
        ot_context_missing(domain)
end

(* A program read with fewer bytes than its image is a logged no-match. *)
fun matched_in{kind:int}{nb,c,m:nat}{n:pos}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int,
    start: int,
    bound: OtInputBound,
    inputLimit: int
): OtContextMatch(kind) =
    if info.image <= bufn_capacity(b) then
        matched_at(b, info, domain, cache, input, count, start, bound, inputLimit)
    else
        unbound(domain)

fun bounded{kind:int}{nb,c:nat}(
    b: !BufN(nb),
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int,
    bound: OtInputBound,
    inputLimit: int
): OtContextMatch(kind) = let
    val+ OtContextProgram{m0}{n0}(info0, domain, cache) = program
    var info: OtContextInfoOf(m0) = info0
in
    matched_in(b, info, domain, cache, input, count, start, bound, inputLimit)
end

implement ot_context_match_bounded_n(b, program, input, count, start, inputLimit) =
    bounded(b, program, input, count, start, BoundGiven(), inputLimit)

fun covered{nb,m:nat | m <= nb}{n,s:nat | s < n}(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    slot: int(s),
    glyph: int
): bool = let
    val result = ot_coverage_index_bound{nb,m}(b, ot_cov_cache_get(cache, slot), glyph)
in
    result.found
end

(* Formats 1 and 2 test slot 0 against the first input glyph before anything else (sets); format 3
   tests the first input slot, which follows the backtrack slots (ot_context_direct_match). *)
fun opens{nb,m:nat | m <= nb}{n:pos}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    cache: !OtCoverageCache(m, n, n),
    glyph: int
): bool = let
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

(* A program read with fewer bytes than its image takes the matching path, which logs it. *)
fun started{nb,m:nat}{n:pos}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    cache: !OtCoverageCache(m, n, n),
    glyph: int
): bool =
    if info.image <= bufn_capacity(b) then
        opens(b, info, cache, glyph)
    else
        true

implement ot_context_may_start(b, program, glyph) = let
    val+ OtContextProgram{m0}{n0}(info0, domain, cache) = program
    var info: OtContextInfoOf(m0) = info0
in
    started(b, info, cache, glyph)
end

implement ot_context_match_n(b, program, input, count, start) =
    bounded(b, program, input, count, start, BoundRest(), 0)

implement ot_context_match_bounded_at{kind}{n,m,c}(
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
    matched_at(b, info, domain, cache, input, count, start, BoundGiven(), inputLimit)
end

implement ot_context_may_start_at{kind}{n,m}(b, program, glyph) = let
    val+ OtContextProgramAt(info0, domain, cache) = program
    var info: OtContextInfoOf(m) = info0
in
    opens(b, info, cache, glyph)
end
