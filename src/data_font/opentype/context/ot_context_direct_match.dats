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
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"

fun member{nb,m,n,s:nat | s < n; m <= nb}(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    slot: int(s),
    glyph: int
): bool = let
    val result = ot_coverage_index_bound{nb,m}(b, ot_cov_cache_get(cache, slot), glyph)
in
    result.found
end

(* Reads input[s+i], i < n, inside the c bytes: 4*(s+i+n) <= c. *)
fun forward
    {nb,m,fuel,i,s,c,sl:nat}
    {n:nat | 4 * (s + i + fuel) <= c; sl + i + fuel <= n; m <= nb}
    .<fuel>.
(
    fuel: int(fuel),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    slot: int(sl),
    i: int(i)
): bool =
    if fuel = 0 then
        true
    else if not(member(b, cache, slot + i, bufn_get32(input, start + i))) then
        false
    else
        forward(fuel - 1, b, cache, input, start, slot, i + 1)

(* Reads input[s-1-i], i < n, with i+n <= s and 4*s <= c. *)
fun backtrack
    {nb,m,fuel,i,s,c:nat}
    {n:nat | i + fuel <= s; 4 * s <= c; i + fuel <= n; m <= nb}
    .<fuel>.
(
    fuel: int(fuel),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    i: int(i)
): bool =
    if fuel = 0 then
        true
    else if not(member(b, cache, i, bufn_get32(input, start - 1 - i))) then
        false
    else
        backtrack(fuel - 1, b, cache, input, start, i + 1)

(* The program's coverage rows must cover the pattern's back+input+look slots: one check per match
   against the cache count, a visible no-match otherwise. *)
fun matched{nb,m,c,s,back,inp,look:nat}{n:nat | 4 * (s + inp + look) <= c; back <= s; m <= nb}(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    back: int(back),
    inp: int(inp),
    look: int(look)
): bool =
    if back + inp + look <= ot_cov_cache_count(cache) then
        (backtrack(back, b, cache, input, start, 0)
            andalso forward(inp, b, cache, input, start, back, 0)
            andalso forward(look, b, cache, input, start + inp, back + inp, 0))
    else
        false

fun fits{nb,m,c,k,s:nat | s < k; 4 * k <= c; m <= nb}{n:nat}(
    b: !BufN(nb),
    p: OtContextPattern,
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int
): bool = let
    val back = airlock_int(p.backCount)
    and inp = airlock_int(p.inputCount)
    and look = airlock_int(p.lookCount)
in
    if ile(p.inputCount, inputLimit) then (
        if back >= 0 then (
            if look >= 0 then (
                if inp >= 0 then (
                    if back <= start then (
                        if inp <= count - start then (
                            if look <= count - start - inp then
                                matched(b, cache, input, start, back, inp, look)
                            else
                                false
                        ) else
                            false
                    ) else
                        false
                ) else
                    false
            ) else
                false
        ) else
            false
    ) else
        false
end

implement ot_context_direct_match{kind}{nb,m}{n}{c,k,s}(
    b,
    info,
    domain,
    cache,
    input,
    count,
    start,
    inputLimit
) = let
    val p = info.pattern
in
    if fits(b, p, cache, input, count, start, inputLimit) then
        ot_context_result(domain, p, 0)
    else
        ot_context_missing(domain)
end
