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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"

fn payload{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    i: natLte(65535)
):<1> GsubLigatureBoundRead(nb) = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), i)
in
    case+ child.kind of
    | ChildMissing() => LigaturesBoundRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => LigaturesBoundRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => ot_ligation_payload(b, child.span, glyphs, h.action)
end

fn append{m,n,i:nat | i < n}(
    info: GsubLigatureInfoOf(m),
    t: OtLigationTables(m, n, i),
    maximum: &natLte(65535) >> natLte(65535)
):<!wrt> OtLigationTables(m, n, i + 1) = let
    val larger: Sz =
        if info.maximum > maximum then
            info.maximum
        else
            maximum
    val () = maximum := larger
in
    ot_ligation_tables_append(t, info)
end

fn refused{m,n,i:nat | i <= n}(
    t: OtLigationTables(m, n, i),
    e: OtError
):<1> OtLigationTablesRead(m) = let
    val () = ot_ligation_tables_dispose(t)
in
    LigationTablesRejected(e)
end

fun read{nb:nat | nb <= SZ_MAX}{n,i:nat | i <= n; n <= 65535} .<n-i>. (
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    t: OtLigationTables(nb, n, i),
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535)
):<1> OtLigationTablesRead(nb) = let
    val+ OtLigationTables(rows, count, filled) = t
in
    if filled = count then
        LigationTablesAccepted(t)
    else
        case+ payload(b, h, glyphs, filled) of
        | ~LigaturesBoundRejected(e) => refused(t, e)
        | ~LigaturesBoundAccepted(info) =>
            case+ ot_ligation_charge{nb,nb}(b, info, remaining) of
            | LigationPaid() => read(b, h, glyphs, append(info, t, maximum), remaining, maximum)
            | LigationUnpaid() => refused(t, ot_error(OtCapacity(), h.span))
            | LigationUnread() => refused(t, ot_error(OtBounds(), h.span))
end

(* The subtable count is a uint16 in the header's type, so a size. *)
implement ot_ligation_tables_read{nb}(b, h, glyphs, maximum) = let
    var remaining: WorkLeft = OT_WORK_BUDGET
    val capacity = bufn_capacity(b)
    val n = h.count
in
    read(b, h, glyphs, ot_ligation_tables_make{nb}(capacity, n), remaining, maximum)
end
