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
fun scripts{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    remaining: &int >> _
): OtLayoutRead(kind) =
    case+ ot_scripts_work_n(b, info, remaining) of
    | ~Some_vt(e) => LayoutRejected(e)
    | ~None_vt() => LayoutAccepted(OtLayoutStructure(ot_layout_info_of{n}(info)))

fun features{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    remaining: &int >> _
): OtLayoutRead(kind) =
    case+ ot_features_work_n(b, info, remaining) of
    | ~Some_vt(e) => LayoutRejected(e)
    | ~None_vt() => scripts{kind}{n}(b, info, remaining)

fun structure{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): OtLayoutRead(kind) = let
    var remaining: int = OT_WORK_BUDGET
in
    case+ ot_lookups_work_n{kind}{n}(b, info, domain, caps, remaining) of
    | ~Some_vt(e) => LayoutRejected(e)
    | ~None_vt() => features{kind}{n}(b, info, remaining)
end

implement ot_layout_parse_n{kind}{n,o,l}(b, s, domain, caps) =
    case+ ot_layout_header_parse_n(b, s) of
    | ~HeaderRejectedOf(e) => LayoutRejected(e)
    | ~HeaderAcceptedOf(info) => structure{kind}{n}(b, info, domain, caps)

fun parse_bound{kind:int}{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): OtLayoutRead(kind) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_layout_parse_n(b, s, domain, caps)
    else
        LayoutRejected(ot_error(OtBounds(), s0))
end

implement ot_layout_parse(b, s, domain, caps) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s, domain, caps)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_layout_info(table) = let
    val+ OtLayoutStructure(info) = table
in
    info
end
