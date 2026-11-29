#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"

fun payload{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int,
    i: int
): OtPositionPayloadRead = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), i)
in
    case+ child.kind of
    | ChildMissing() => PositionPayloadRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => PositionPayloadRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => ot_position_payload_resolve(b, child.span, glyphs, h.action)
end

fun read{nb:nat}{n,k:nat} .<n>. (
    left: int(n),
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int,
    xs: list_vt(OtPositionPayload, k),
    count: int(k),
    remaining: &int >> _
): OtPositionTablesRead =
    if left = 0 then
        PositionTablesAccepted(ot_position_tables_make(xs, count))
    else
        case+ payload(b, h, glyphs, left - 1) of
        | ~PositionPayloadRejected(e) => let
                val () = ot_position_payload_list_dispose(xs)
            in
                PositionTablesRejected(e)
            end
        | ~PositionPayloadAccepted(p) =>
            if ot_position_payload_charge(p, remaining) then
                read(left - 1, b, h, glyphs, list_vt_cons(p, xs), count + 1, remaining)
            else let
                val () = ot_position_payload_dispose(p)
                and () = ot_position_payload_list_dispose(xs)
            in
                PositionTablesRejected(ot_error(OtCapacity(), h.span))
            end

(* The lookup header validated the subtable count; a negative one is rejected visibly. *)
implement ot_position_tables_read(b, h, glyphs) = let
    var remaining: int = OT_WORK_BUDGET
in
    case+ nat_ix(h.count) of
    | ~Some_vt(n) => read(n, b, h, glyphs, list_vt_nil(), 0, remaining)
    | ~None_vt() => let
            val () = println!("event=position_lookup_ingest status=rejected reason=negative_count")
        in
            PositionTablesRejected(ot_error(OtBounds(), h.span))
        end
end
