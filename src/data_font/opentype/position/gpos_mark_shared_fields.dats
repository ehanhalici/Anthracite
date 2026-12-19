#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"

(* Word i of k words (k a uint16): 4*(i+n) <= c is the proof, with i+n <= k. The anchor offset of
   record i is the second word of the record: 4 + 4*i. *)
fun record_fill{c,n,i:nat | 4 * (i + n) <= c; i + n <= 65535} .<n>. (
    n: int(n),
    b: !BufN(c),
    index: int(i)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(b, index, arith_add(4, arith_mul(4, index)))
    in
        record_fill(arith_sub(n, 1), b, arith_add(index, 1))
    end

implement gpos_mark_record_fields{k}(k) =
    if k = 0 then
        buf_make(0)
    else let
        val b = bufn_make(arith_mul(4, k))
        val () = bufn_set_len(b, arith_mul(4, k))
        val () = record_fill(k, b, 0)
    in
        buf_index_close(b)
    end

(* Word i of k words: 4*(i+n) <= c is the proof, and c is an int, so the offset 2 + 2*i of word i
   is a proven sum. *)
fun attachment_fill{c,n,i:nat | 4 * (i + n) <= c; c <= I32_MAX} .<n>. (
    n: int(n),
    b: !BufN(c),
    index: int(i)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(b, index, arith_add(2, arith_mul(index, 2)))
    in
        attachment_fill(arith_sub(n, 1), b, arith_add(index, 1))
    end

implement gpos_attachment_fields(k) =
    if k = 0 then
        buf_make(0)
    else let
        val b = bufn_make(arith_mul(4, k))
        val () = bufn_set_len(b, arith_mul(4, k))
        val () = attachment_fill(k, b, 0)
    in
        buf_index_close(b)
    end
