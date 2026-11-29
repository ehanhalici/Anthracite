#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_work.sats"

(* Word slot s .. s+n-1 of a table of c bytes: 4*(s+n) <= c is the proof. *)
fun fields{c,n,s:nat | 4 * (s + n) <= c} .<n>. (
    n: int(n),
    output: !BufN(c),
    slot: int(s),
    at: int
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(output, slot, at)
    in
        fields(n - 1, output, slot + 1, iadd(at, 2))
    end

implement gsub_reverse_fields{m,b,l}(info) = let
    val total = info.back + info.look + 1
    val output = bufn_make(4 * total)
    val () = bufn_set32(output, 0, 2)
    val () = fields(info.back, output, 1, 6)
    val () = fields(info.look, output, info.back + 1, iadd(8, imul(info.back, 2)))
    val () = bufn_set_len(output, 4 * total)
in
    buf_index_close(output)
end
