#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/mem_bytes.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"

fn payload{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: OtGlyphCount,
    i: natLte(65535)
):<1> OtPositionPayloadRead(nb) = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), i)
in
    case+ child.kind of
    | ChildMissing() => PositionPayloadRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => PositionPayloadRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => ot_position_payload_resolve(b, child.span, glyphs, h.action)
end

(* The rows still to read (n) and those read (k) always add up to the subtable count (total): the
   list the loop builds is that long when it ends, and no row index is ever counted upward. *)
fun read{nb:nat}{total,n,k:nat | n + k == total; total <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: OtGlyphCount,
    xs: list_vt(OtPositionPayloadOf(nb), k),
    total: int(total),
    remaining: &MemBytes >> MemBytes
):<1> OtPositionTablesRead(nb) =
    if left = 0 then
        PositionTablesAccepted(ot_position_tables_make(xs, total))
    else
        case+ payload(b, h, glyphs, left - 1) of
        | ~PositionPayloadRejected(e) => let
                val () = ot_position_payload_list_dispose(xs)
            in
                PositionTablesRejected(e)
            end
        | ~PositionPayloadAccepted(p) =>
            if ot_position_payload_charge(p, remaining) then
                read(left - 1, b, h, glyphs, list_vt_cons(p, xs), total, remaining)
            else let
                val () = ot_position_payload_dispose(p)
                and () = ot_position_payload_list_dispose(xs)
            in
                PositionTablesRejected(ot_error(OtCapacity(), h.span))
            end

(* The lookup header stores the subtable count as a uint16 in its type: no narrowing here. *)
implement ot_position_tables_read(b, h, glyphs) = let
    var remaining: MemBytes = g1int2int_int_llint(OT_WORK_BUDGET)
    val n = h.count
in
    read(n, b, h, glyphs, list_vt_nil(), n, remaining)
end
