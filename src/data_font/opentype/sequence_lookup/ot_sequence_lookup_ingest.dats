#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"

fn payload{nb:nat}{kind:int}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    d: GsubSequenceDomain(kind),
    i: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubSequenceBoundRead(kind, nb) = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), i)
in
    case+ child.kind of
    | ChildMissing() => SequencesBoundRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => SequencesBoundRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => ot_sequence_payload(b, child.span, h.action, glyphs, d, remaining)
end

fun read{nb:nat}{n,i:nat | i <= n; n <= 65535}{kind:int} .<n-i>. (
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    d: GsubSequenceDomain(kind),
    t: OtSequenceTables(nb, n, i),
    remaining: &WorkLeft >> WorkLeft
):<1> OtSequenceTablesRead(nb) = let
    val+ OtSequenceTables(rows, count, filled) = t
in
    if filled = count then
        SequenceTablesAccepted(t)
    else
        case+ payload(b, h, glyphs, d, filled, remaining) of
        | ~SequencesBoundRejected(e) => let
                val () = ot_sequence_tables_dispose(t)
            in
                SequenceTablesRejected(e)
            end
        | ~SequencesBoundAccepted(info) =>
            read(b, h, glyphs, d, ot_sequence_tables_append(t, info), remaining)
end

implement ot_sequence_tables_read{kind}{nb}(b, h, glyphs, d) = let
    var remaining: WorkLeft = OT_WORK_BUDGET
    val charged = ot_layout_charge(remaining, h.count + 1)
in
    if not(charged) then
        SequenceTablesRejected(ot_error(OtCapacity(), h.span))
    else let
        val n = h.count
    in
        read(b, h, glyphs, d, ot_sequence_tables_make{nb}(bufn_capacity(b), n), remaining)
    end
end
