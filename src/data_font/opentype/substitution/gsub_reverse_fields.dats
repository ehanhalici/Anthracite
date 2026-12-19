#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_work.sats"

(* Word slot s .. s+n-1 of a table of c bytes: 4*(s+n) <= c is the proof. The stored offsets run on from
   at by two, and the last one is below the table's span (a + 2*n <= SZ_MAX). *)
fun fields{c,n,s,a:nat | 4 * (s + n) <= c; s + n <= SZ_MAX; a + 2 * n <= SZ_MAX} .<n>. (
    n: int(n),
    output: !BufN(c),
    slot: int(s),
    at: int(a)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(output, slot, at)
    in
        fields(n - 1, output, slot + 1, at + 2)
    end

implement gsub_reverse_fields{m,b,l}(info) = let
    val total = info.back + info.look + 1
    val output = bufn_make(4 * total)
    val () = bufn_set32(output, 0, 2)
    val () = fields(info.back, output, 1, 6)
    val () = fields(info.look, output, info.back + 1, 8 + info.back * 2)
    val () = bufn_set_len(output, 4 * total)
in
    buf_index_close(output)
end
