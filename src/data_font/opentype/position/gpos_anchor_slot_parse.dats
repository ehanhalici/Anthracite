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
staload "data_font/opentype/position/gpos_value_work.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"

fn missing(parent: OtSpan, presence: OtAnchorPresence):<> OtAnchorSlotRead =
    case+ presence of
    | AnchorOptional() => AnchorSlotAccepted(ot_anchor_missing())
    | AnchorRequired() => AnchorSlotRejected(ot_error(OtReference(), parent))

(* The floor lies inside the parent (its type). *)
implement ot_anchor_slot_parse_at{n,o,l,f}{r}(b, parent, offset, floor, presence) = let
    val child = ot_child_at{n,o,l}(parent, offset, floor)
in
    case+ child.kind of
    | ChildMissing() => missing(parent, presence)
    | ChildInvalid() => AnchorSlotRejected(ot_error(OtBounds(), parent))
    | ChildPresent() =>
        case+ ot_anchor_parse_n(b, child.span) of
        | ~AnchorRejected(e) => AnchorSlotRejected(e)
        | ~AnchorAccepted(a) => AnchorSlotAccepted(@{kind = AnchorPresent(), anchor = a})
end

(* The caller's floor is any int: one inside the parent is accepted, any other is the bounds error
   (the test-only face's one gate; the lift is airlock_int, the comparisons are the face's own). *)
fn slot_floor{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}{r:int}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    offset: int(r),
    floor0: int,
    presence: OtAnchorPresence
):<1> OtAnchorSlotRead = let
    val image = bufn_capacity(b) (* its type states n <= SZ_MAX *)
    val floor = airlock_int(floor0)
in
    if floor < 0 then
        AnchorSlotRejected(ot_error(OtBounds(), parent))
    else if floor > parent.length then
        AnchorSlotRejected(ot_error(OtBounds(), parent))
    else
        ot_anchor_slot_parse_at(b, parent, offset, floor, presence)
end

fn slot_bound{n:nat}{r:int}(
    b: !BufN(n),
    p0: OtSpan,
    offset: int(r),
    floor: int,
    presence: OtAnchorPresence
):<1> OtAnchorSlotRead = let
    val p = ot_span_lift(p0)
in
    if ot_span_in(bufn_len(b), p) then
        slot_floor(b, p, offset, floor, presence)
    else
        AnchorSlotRejected(ot_error(OtBounds(), p0))
end

implement ot_anchor_slot_parse{r}(b, parent, offset, floor, presence) = let
    val () = buf_index_borrow(b)
    val r = slot_bound(b, parent, offset, floor, presence)
    val () = buf_unindex_borrow(b)
in
    r
end
