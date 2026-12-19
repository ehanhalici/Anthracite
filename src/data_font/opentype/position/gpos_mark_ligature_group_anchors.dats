#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/arith_strict.hats"
#include "foundation/saturating.hats"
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

(* The anchors of the group are its rows after the count word: anchor k of the n - r read so far is
   the offset at 2 + 2 * k (the cache holds the start rows of the groups before, so the rows of this
   group follow them in order), and none of them reads below the floor 2 + 2 * n, the end of the
   rows, which is tested against the span once per anchor, as the anchor reader's gate did. *)
fun fill
    {bn,so,sl,n,i:nat | so + sl <= bn; so + sl <= SZ_MAX; i <= n}
    {p,r:nat | r <= p; 2 + 2 * p <= SZ_MAX}
    .<r>.
(
    remaining: int(r),
    b: !BufN(bn),
    sp: OtSpanAt(so, sl),
    group: GposLigatureGroup,
    anchors: int(p),
    cache: OtAnchorCache(n, i)
):<1> GposLigatureAnchorPartial(n) = let
    val filled = ot_anchor_cache_filled(cache)
    and capacity = ot_anchor_cache_count(cache)
    val field = 2 + 2 * (anchors - remaining)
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
            val floor = 2 + 2 * anchors
        in
            if floor > sp.length then let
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
                    fill(remaining - 1, b, sp, group, anchors, ot_anchor_cache_append(cache, v))
        end
    end
end

(* The stored group span is bound to the image once per group. *)
fn bound{bn,n,i:nat | i <= n}(
    b: !BufN(bn),
    group: GposLigatureGroup,
    cache: OtAnchorCache(n, i)
):<1> GposLigatureAnchorPartial(n) = let
    val sp = ot_span_lift(group.span)
    val anchors = group.anchors
in
    if ot_span_in(bufn_len(b), sp) then
        fill(anchors, b, sp, group, anchors, cache)
    else let
        val () = ot_anchor_cache_dispose(cache)
    in
        LigatureAnchorsRejected(ot_error(OtBounds(), group.span))
    end
end

(* Per group: no allocation. *)
implement gpos_ligature_group_anchors{bn,n,i}(b, group, cache) = bound(b, group, cache)

(* The running total is held to the int range (foundation/saturating.hats). *)
implement gpos_ligature_group_row(span, components, anchors, total) =
    @{
        group = @{span = span, components = components, start = total, anchors = anchors},
        next = saturating_sum(total, anchors)
    }
