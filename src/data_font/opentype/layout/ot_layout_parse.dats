#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"

(* The table is parsed over the image: the header binds every descriptor to the bytes and the
   validators read them by proven indices. The stored table keeps the unindexed descriptors. *)
fn scripts{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutTableInfoOf(n),
    remaining: &WorkLeft >> WorkLeft
):<1> OtLayoutBoundRead(kind, n) =
    case+ ot_scripts_work_n(b, info, remaining) of
    | ~Some_vt(e) => LayoutBoundRejected(e)
    | ~None_vt() => LayoutBoundAccepted(OtLayoutStructureOf(info))

fn features{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutTableInfoOf(n),
    remaining: &WorkLeft >> WorkLeft
):<1> OtLayoutBoundRead(kind, n) =
    case+ ot_features_work_n(b, info, remaining) of
    | ~Some_vt(e) => LayoutBoundRejected(e)
    | ~None_vt() => scripts{kind}{n}(b, info, remaining)

fn structure{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
):<1> OtLayoutBoundRead(kind, n) = let
    var remaining: WorkLeft = OT_WORK_BUDGET
in
    case+ ot_lookups_work_n{kind}(b, info.lookups, info.lookupCount, domain, caps, remaining) of
    | ~LookupsWorkRejected(e) => LayoutBoundRejected(e)
    | ~LookupsWorkDone() => features{kind}{n}(b, info, remaining)
end

implement ot_layout_parse_n{kind}{n,o,l}(b, s, domain, caps) =
    case+ ot_layout_header_parse_n(b, s) of
    | ~HeaderRejectedOf(e) => LayoutBoundRejected(e)
    | ~HeaderAcceptedOf(info) => structure{kind}{n}(b, info, domain, caps)

implement ot_layout_table_info(table) = let
    val+ OtLayoutStructureOf(info) = table
in
    info
end

implement ot_layout_dispose_of(table) = let
    val+ ~OtLayoutStructureOf(info) = table
in
    ()
end
