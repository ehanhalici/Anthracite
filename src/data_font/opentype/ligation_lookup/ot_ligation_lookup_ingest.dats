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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"

fun payload{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    i: int
): GsubLigatureBoundRead(nb) = let
    val child = ot_lookup_subtable_child_in(b, h.span, ot_lookup_header_floor(h), i)
in
    case+ child.kind of
    | ChildMissing() => LigaturesBoundRejected(ot_error(OtBounds(), h.span))
    | ChildInvalid() => LigaturesBoundRejected(ot_error(OtBounds(), h.span))
    | ChildPresent() => ot_ligation_payload(b, child.span, glyphs, h.action)
end

fun append{m,n,i:nat | i < n}(
    info: GsubLigatureInfoOf(m),
    t: OtLigationTables(m, n, i),
    maximum: &int >> _
): OtLigationTables(m, n, i + 1) = let
    val () = maximum := imax(maximum, info.maximum)
in
    ot_ligation_tables_append(t, info)
end

fun read{nb:nat}{n,i:nat | i <= n} .<n-i>. (
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    t: OtLigationTables(nb, n, i),
    remaining: &int >> _,
    maximum: &int >> _
): OtLigationTablesRead(nb) = let
    val+ OtLigationTables(rows, count, filled) = t
in
    if filled = count then
        LigationTablesAccepted(t)
    else
        case+ payload(b, h, glyphs, filled) of
        | ~LigaturesBoundRejected(e) => let
                val () = ot_ligation_tables_dispose(t)
            in
                LigationTablesRejected(e)
            end
        | ~LigaturesBoundAccepted(info) =>
            if ot_ligation_charge{nb,nb}(b, info, remaining) then
                read(b, h, glyphs, append(info, t, maximum), remaining, maximum)
            else let
                val () = ot_ligation_tables_dispose(t)
            in
                LigationTablesRejected(ot_error(OtCapacity(), h.span))
            end
end

(* The lookup header validated the subtable count; a negative one is rejected visibly. *)
implement ot_ligation_tables_read{nb}(b, h, glyphs, maximum) = let
    var remaining: int = OT_WORK_BUDGET
in
    case+ nat_ix(h.count) of
    | ~Some_vt(n) =>
        read(b, h, glyphs, ot_ligation_tables_make{nb}(bufn_capacity(b), n), remaining, maximum)
    | ~None_vt() => let
            val () = println!("event=ligation_lookup_ingest status=rejected reason=negative_count")
        in
            LigationTablesRejected(ot_error(OtBounds(), h.span))
        end
end
