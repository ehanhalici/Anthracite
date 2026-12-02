#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"
staload "data_text/script/script.sats"
staload "data_text/script/script_work.sats"

(* A 32-bit word of the Script_Extensions table, composed from its four bytes in the order
   bufn_set32 writes them (little-endian): each byte is 0..255 in its type, so the word is an
   int whose range the type states, read with no lift and no run-time check. *)
fn script_word{c,i:nat | c <= SZ_MAX; 4 * i + 4 <= c}(b: !BufN(c), i: int(i)): I32 = let
    val o = 4 * i
    val b0 = bufn_get(b, o)
    val b1 = bufn_get(b, o + 1)
    val b2 = bufn_get(b, o + 2)
    val b3 = bufn_get(b, o + 3)
    val low = b0 + 256 * b1 + 65536 * b2
in
    if b3 < 128 then
        low + 16777216 * b3
    else
        low + 16777216 * (b3 - 256)
end

(* Word readers of the Script_Extensions table: row r field f (word 4+4r+f)
   and tag k (word 4+4n+k), both proven in range by the capacity index. *)
fn ext_row{c,n:nat | c <= SZ_MAX; 16 + 16 * n <= c}{r:nat | r < n}{f:nat | f < 4}(
    b: !BufN(c),
    count: int(n),
    r: int(r),
    f: int(f)
): I32 = script_word(b, 4 + 4 * r + f)

fn ext_tag{c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}{k:nat | k < m}(
    b: !BufN(c),
    rows: int(n),
    total: int(m),
    k: int(k)
): I32 = script_word(b, 4 + 4 * rows + k)

(* left items of width work steps each, taken from a budget of remaining steps: the steps left,
   or ~1 when they cost more than remains (left * width > remaining). The product is never
   formed, so no bound on it is needed; the walk is one step per item. *)
fun script_charged{n,w,r:nat | w > 0} .<n>. (
    left: int(n),
    width: int(w),
    remaining: int(r)
):<> [k:int | ~1 <= k; k <= r] int(k) =
    if left = 0 then
        remaining
    else if width > remaining then
        ~1
    else
        script_charged(left - 1, width, remaining - width)
