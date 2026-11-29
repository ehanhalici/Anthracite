#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"

(* The stored array span (a descriptor in GposMarkInfo) is bound to the image once per cache. *)
fun read_bound{bn,k:nat}(
    b: !BufN(bn),
    s0: OtSpan,
    k: int(k),
    floor: int,
    role: GposMarkFields,
    presence: OtAnchorPresence
): OtAnchorCacheRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then let
        var fields: Buf = gpos_mark_fields(k, role)
        val read = ot_anchor_cache_read_n(b, s, fields, floor, presence)
        val () = buf_free(fields)
    in
        read
    end else
        AnchorCacheRejected(ot_error(OtBounds(), s0))
end

implement gpos_mark_anchors{n}(b, s, count, floor, role, presence) =
    if not(ot_anchor_cache_capacity(count)) then
        AnchorCacheRejected(ot_error(OtCapacity(), s))
    else
        case+ nat_ix(count) of
        | ~None_vt() => let
                val () = println!("event=gpos_mark_anchors status=rejected reason=negative_count")
            in
                AnchorCacheRejected(ot_error(OtBounds(), s))
            end
        | ~Some_vt(k) => read_bound(b, s, k, floor, role, presence)
