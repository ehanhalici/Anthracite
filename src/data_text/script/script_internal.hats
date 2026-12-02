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

(* Word readers of the Script_Extensions table: row r field f (word 4+4r+f)
   and tag k (word 4+4n+k), both proven in range by the capacity index. *)
fn ext_row{c,n:nat | c <= SZ_MAX; 16 + 16 * n <= c}{r:nat | r < n}{f:nat | f < 4}(
    b: !BufN(c),
    count: int(n),
    r: int(r),
    f: int(f)
): I32 = bufn_get32(b, 4 + 4 * r + f)

fn ext_tag{c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}{k:nat | k < m}(
    b: !BufN(c),
    rows: int(n),
    total: int(m),
    k: int(k)
): I32 = bufn_get32(b, 4 + 4 * rows + k)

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
