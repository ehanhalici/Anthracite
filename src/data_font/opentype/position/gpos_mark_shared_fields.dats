#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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
): void =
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

(* Word i of k words: 4*(i+n) <= c is the proof. The count is a number the font fixes by a product,
   so the offsets of its words have no bound the type could carry. *)
fun attachment_fill{c,n,i:nat | 4 * (i + n) <= c} .<n>. (
    n: int(n),
    b: !BufN(c),
    index: int(i)
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(b, index, iadd(2, imul(index, 2)))
    in
        attachment_fill(n - 1, b, index + 1)
    end

implement gpos_attachment_fields(k) =
    if k = 0 then
        buf_make(0)
    else let
        val b = bufn_make(4 * k)
        val () = bufn_set_len(b, 4 * k)
        val () = attachment_fill(k, b, 0)
    in
        buf_index_close(b)
    end
