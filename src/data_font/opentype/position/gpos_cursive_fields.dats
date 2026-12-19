#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_cursive_work.sats"

(* Word i of 2k words (k a uint16): 4*(i+n) <= c is the proof, with i+n <= 2k. *)
fun fill{c,n,i:nat | 4 * (i + n) <= c; i + n <= 131070} .<n>. (
    n: int(n),
    fields: !BufN(c),
    index: int(i)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(fields, index, 6 + index * 2)
    in
        fill(n - 1, fields, index + 1)
    end

implement gpos_cursive_fields{n}(k) =
    if k = 0 then
        buf_make(0)
    else let
        val b = bufn_make(8 * k)
        val () = bufn_set_len(b, 8 * k)
        val () = fill(2 * k, b, 0)
    in
        buf_index_close(b)
    end
