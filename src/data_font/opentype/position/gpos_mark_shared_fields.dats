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
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"

fun field(index: int, role: GposMarkFields): int =
    case+ role of
    | MarkRecordFields() => iadd(4, imul(index, 4))
    | AttachmentFields() => iadd(2, imul(index, 2))

(* Word i of k words: 4*(i+n) <= c is the proof. *)
fun fill{c,n,i:nat | 4 * (i + n) <= c} .<n>. (
    n: int(n),
    b: !BufN(c),
    index: int(i),
    role: GposMarkFields
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(b, index, field(index, role))
    in
        fill(n - 1, b, index + 1, role)
    end

implement gpos_mark_fields(k, role) =
    if k = 0 then
        buf_make(0)
    else let
        val b = bufn_make(4 * k)
        val () = bufn_set_len(b, 4 * k)
        val () = fill(k, b, 0, role)
    in
        buf_index_close(b)
    end
