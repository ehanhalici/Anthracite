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
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_work.sats"

(* The floor is a number the parse computed from the font (a product of two uint16), so it is tested
   against the span at every anchor, as the anchor reader's gate did (the lift is airlock_int, the
   comparisons are the gate's own). *)
fun fill{bn,so,sl,n,i:nat | so + sl <= bn; so + sl <= SZ_MAX; i <= n}{r:nat} .<r>. (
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
        end else let
            val floor = airlock_int(group.floor)
        in
            if floor < 0 then let
                val () = ot_anchor_cache_dispose(cache)
            in
                LigatureAnchorsRejected(ot_error(OtBounds(), sp))
            end else if floor > sp.length then let
                val () = ot_anchor_cache_dispose(cache)
            in
                LigatureAnchorsRejected(ot_error(OtBounds(), sp))
            end else
                case+ ot_anchor_slot_parse_at(b, sp, w.value, floor, AnchorOptional()) of
                | ~AnchorSlotRejected(e) => let
                        val () = ot_anchor_cache_dispose(cache)
                    in
                        LigatureAnchorsRejected(e)
                    end
                | ~AnchorSlotAccepted(v) =>
                    fill(arith_sub(remaining, 1), b, sp, group, ot_anchor_cache_append(cache, v))
        end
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

(* The classes are a uint16: twice them is exact. The products with the component count and the
   running total are the plain arithmetic this file exists for. *)
implement gpos_ligature_group_row(span, components, classes, total) = let
    val stride = arith_mul(classes, 2)
    val count = imul(components, classes)
    val floor = iadd(2, imul(components, stride))
in
    @{
        group = @{span = span, components = components, start = total, floor = floor},
        next = iadd(total, count)
    }
end
