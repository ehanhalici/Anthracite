#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "effect/need.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"
staload "data_text/script/script.sats"
staload "data_text/script/script_work.sats"

vtypedef ScriptExtensionRows(l:addr,n:int,m:int) = arrayptr(ScriptExtensionRow(m), l, n)
vtypedef ScriptTags(l:addr,m:int) = arrayptr(ScriptTag, l, m)

(* Row r and tag k of the typed Script_Extensions table: the index is proven in range, the
   element's ranges come from its type. *)
fn ext_row{n,m:nat}{r:nat | r < n}{l:addr}(
    rows: !ScriptExtensionRows(l, n, m),
    r: int(r)
):<> ScriptExtensionRow(m) = arrayptr_get_at<ScriptExtensionRow(m)>(rows, g1int2uint_int_size(r))

fn ext_tag{m:nat}{k:nat | k < m}{l:addr}(tags: !ScriptTags(l, m), k: int(k)):<> ScriptTag =
    arrayptr_get_at<ScriptTag>(tags, g1int2uint_int_size(k))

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
