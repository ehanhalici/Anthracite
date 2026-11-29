#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_mirror.sats"

fun search{c,n:nat | 8 * n <= c}{low,high:nat | low <= high; high <= n} .<high-low>. (
    rows: !BufN(c),
    count: int(n),
    cp: int,
    low: int(low),
    high: int(high)
): int =
    if low >= high then
        cp
    else let
        val mid = low + (high - low) / 2
    in
        let
            val value = bufn_get32(rows, 2 * mid)
        in
            if ilt(cp, value) then
                search(rows, count, cp, low, mid)
            else if igt(cp, value) then
                search(rows, count, cp, mid + 1, high)
            else
                bufn_get32(rows, 2 * mid + 1)
        end
    end

implement bidi_mirror_codepoint(data, cp, level) =
    if ieq(imod(level, 2), 0) then
        checked_nat("bidi_mirror_codepoint", cp)
    else let
        val+ BidiMirrors(rows, count) = data
    in
        checked_nat("bidi_mirror_codepoint", search(rows, count, cp, 0, count))
    end

implement bidi_mirrors_dispose(data) = let
    val+ ~BidiMirrors(rows, count) = data
in
    bufn_free(rows)
end
