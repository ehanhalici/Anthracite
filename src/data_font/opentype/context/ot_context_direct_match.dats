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
#include "foundation/arith_strict.hats"

fn member{nb,m,n,s:nat}{g:int | s < n; m <= nb}(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    slot: int(s),
    glyph: int(g)
):<1> bool = let
    val result = ot_coverage_index_bound_at{nb,m}(b, ot_cov_cache_get(cache, slot), glyph)
in
    result.found
end

(* Reads input[s+i] for the left slots still to check, inside the c bytes: 4*(s+i+left) <= c. *)
fun forward
    {nb,m,left,i,s,c,sl:nat}
    {n:nat |
        4 * (s + i + left) <= c;
        c <= SZ_MAX;
        sl + i + left <= n;
        sl + i + left <= 196605;
        m <= nb
    }
    .<left>.
(
    left: int(left),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    slot: int(sl),
    i: int(i)
):<1> Bool =
    if left = 0 then
        true
    else if not(member(b, cache, slot + i, bufn_get32(input, start + i))) then
        false
    else
        forward(left - 1, b, cache, input, start, slot, i + 1)

(* Reads input[s-1-i] for the left slots still to check, with i+left <= s and 4*s <= c. *)
fun backtrack
    {nb,m,left,i,s,c:nat}
    {n:nat | i + left <= s; 4 * s <= c; c <= SZ_MAX; i + left <= n; i + left <= 65535; m <= nb}
    .<left>.
(
    left: int(left),
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    i: int(i)
):<1> Bool =
    if left = 0 then
        true
    else if not(member(b, cache, i, bufn_get32(input, start - 1 - i))) then
        false
    else
        backtrack(left - 1, b, cache, input, start, i + 1)

(* The program's coverage rows must cover the pattern's back+input+look slots: one check per match
   against the cache count, a visible no-match otherwise. *)
fun matched
    {nb,m,c,s,back,inp,look:nat}
    {n:nat |
        4 * (s + inp + look) <= c;
        c <= SZ_MAX;
        back <= s;
        back <= 65535;
        inp <= 65535;
        look <= 65535;
        m <= nb
    }
(
    b: !BufN(nb),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    start: int(s),
    back: int(back),
    inp: int(inp),
    look: int(look)
):<1> Bool =
    if back + inp + look <= ot_cov_cache_count(cache) then
        if not(backtrack(back, b, cache, input, start, 0)) then
            false
        else if not(forward(inp, b, cache, input, start, back, 0)) then
            false
        else
            forward(look, b, cache, input, start + inp, back + inp, 0)
    else
        false

fn fits
    {nb,m,c,k,s,w,mp:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX; m <= nb}
    {n,ic:nat | ic <= 65535}
(
    b: !BufN(nb),
    p: OtContextPatternAt(mp, ic),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w)
):<1> [r:bool | ~r || (1 <= ic && ic <= w)] bool(r) = let
    val back = p.backCount
    and inp = p.inputCount
    and look = p.lookCount
in
    if inp > inputLimit then
        false
    else if inp < 1 then
        false
    else if back > start then
        false
    else if look > count - start - inp then
        false
    else
        matched(b, cache, input, start, back, inp, look)
end

implement ot_context_direct_match{kind}{nb,m}{n}{c,k,s,w}(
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
    if fits{nb,m,c,k,s,w,m}(b, p, cache, input, count, start, inputLimit) then
        ot_context_result{kind}{w,m}(domain, p)
    else
        ot_context_missing{kind}{w}(domain)
end
