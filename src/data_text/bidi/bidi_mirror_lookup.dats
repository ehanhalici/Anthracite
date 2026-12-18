#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
#include "data_text/private/text_nat.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_mirror.sats"

fun search{c,n:nat | 8 * n <= c; c <= SZ_MAX}{low,high:nat | low <= high; high <= n} .<high-low>. (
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

(* cp is a plain int on the face (its callers read it untyped), so the result is read once. *)
fn mirrored(data: !BidiMirrors, cp: int, level: BidiLevel): int =
    if level % 2 = 0 then
        cp
    else let
        val+ BidiMirrors(rows, count) = data
    in
        search(rows, count, cp, 0, count)
    end

implement bidi_mirror_codepoint(data, cp, level) =
    text_nat_of("bidi_mirror_codepoint", mirrored(data, cp, level))

implement bidi_mirrors_dispose(data) = let
    val+ ~BidiMirrors(rows, count) = data
in
    bufn_free(rows)
end
