#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"
staload "data_text/script/script.sats"
staload "data_text/script/script_work.sats"

(* Word readers of the Script_Extensions table: row r field f (word 4+4r+f)
   and tag k (word 4+4n+k), both proven in range by the capacity index. *)
fun ext_row{c,n:nat | 16 + 16 * n <= c}{r:nat | r < n}{f:nat | f < 4}(
    b: !BufN(c),
    count: int(n),
    r: int(r),
    f: int(f)
): int = bufn_get32(b, 4 + 4 * r + f)

fun ext_tag{c,n,m:nat | 16 + 16 * n + 4 * m <= c}{k:nat | k < m}(
    b: !BufN(c),
    rows: int(n),
    total: int(m),
    k: int(k)
): int = bufn_get32(b, 4 + 4 * rows + k)
