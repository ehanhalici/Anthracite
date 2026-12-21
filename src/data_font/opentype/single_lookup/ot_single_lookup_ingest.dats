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
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"

fn payload{nb:nat}(
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: OtGlyphCount,
    i: natLte(65535)
):<1> GsubSingleBoundRead(nb) = let
    val child = ot_lookup_subtable_child_in(b, h.span, h.floor, i)
in
    case+ child.kind of
    | ChildMissing() => SingleBoundRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => SingleBoundRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => ot_single_payload(b, child.span, h.envelope, glyphs)
end

fun read{nb:nat}{n,i:nat | i <= n; n <= 65535} .<n-i>. (
    b: !BufN(nb),
    h: OtSingleHeader,
    glyphs: OtGlyphCount,
    t: OtSingleTables(nb, n, i)
):<1> OtSingleTablesRead(nb) = let
    val+ OtSingleTables(rows, count, filled) = t
in
    if filled = count then
        SingleTablesAccepted(t)
    else
        case+ payload(b, h, glyphs, filled) of
        | ~SingleBoundRejected(e) => let
                val () = ot_single_tables_dispose(t)
            in
                SingleTablesRejected(e)
            end
        | ~SingleBoundAccepted(info) => read(b, h, glyphs, ot_single_tables_append(t, info))
end

(* The subtable count is a uint16 in the header's type. *)
implement ot_single_tables_read{nb}(b, h, glyphs) = let
    val n = h.count
in
    read(b, h, glyphs, ot_single_tables_make{nb}(n))
end
