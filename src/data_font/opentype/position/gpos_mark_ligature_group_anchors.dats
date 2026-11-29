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
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_work.sats"

fun fill{bn,so,sl,n,i:nat | so + sl <= bn; i <= n}{r:nat} .<r>. (
    remaining: int(r),
    b: !BufN(bn),
    sp: OtSpanAt(so, sl),
    group: GposLigatureGroup,
    cache: OtAnchorCache(n, i)
): GposLigatureAnchorPartial(n) = let
    val filled = ot_anchor_cache_filled(cache)
    and capacity = ot_anchor_cache_count(cache)
    val field = iadd(2, imul(isub(filled, group.start), 2))
in
    if remaining = 0 then
        LigatureAnchorsPartial(cache)
    else if filled = capacity then let
        val () = ot_anchor_cache_dispose(cache)
    in
        LigatureAnchorsRejected(ot_error(OtReference(), group.span))
    end else let
        val w = ot_u16_row(b, sp, field)
    in
        if not(w.ok) then let
            val () = ot_anchor_cache_dispose(cache)
        in
            LigatureAnchorsRejected(ot_error(OtBounds(), group.span))
        end else
            case+ ot_anchor_slot_parse_n(b, sp, w.value, group.floor, AnchorOptional()) of
            | ~AnchorSlotRejected(e) => let
                    val () = ot_anchor_cache_dispose(cache)
                in
                    LigatureAnchorsRejected(e)
                end
            | ~AnchorSlotAccepted(v) =>
                fill(remaining - 1, b, sp, group, ot_anchor_cache_append(cache, v))
    end
end

(* The stored group span is bound to the image once per group. *)
fun bound{bn,n,i:nat | i <= n}{r:nat}(
    remaining: int(r),
    b: !BufN(bn),
    group: GposLigatureGroup,
    cache: OtAnchorCache(n, i)
): GposLigatureAnchorPartial(n) = let
    val sp = ot_span_lift(group.span)
in
    if ot_span_in(bufn_len(b), sp) then
        fill(remaining, b, sp, group, cache)
    else let
        val () = ot_anchor_cache_dispose(cache)
    in
        LigatureAnchorsRejected(ot_error(OtBounds(), group.span))
    end
end

(* Per group: no allocation; a negative product is rejected visibly, never clamped. *)
implement gpos_ligature_group_anchors{bn,n,i}(b, group, classes, cache) = let
    val n = airlock_int(imul(group.components, classes))
in
    if n >= 0 then
        bound(n, b, group, cache)
    else let
        val () = println!("event=gpos_ligature_group status=rejected reason=negative_anchor_count")
        val () = ot_anchor_cache_dispose(cache)
    in
        LigatureAnchorsRejected(ot_error(OtBounds(), group.span))
    end
end
