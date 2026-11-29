#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"

fun entry{n,o,l,c,i:nat | o + l <= n; 6 + 2 * c <= l; i < c}{f:int}{kind:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    count: int(c),
    i: int(i),
    floor: int(f)
): OtExtensionRead(kind) = let
    val child = ot_child_n{n,o,l}(s, ot_u16n(b, s, 6 + 2 * i), floor)
in
    case+ child.kind of
    | ChildMissing() => ExtensionRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => ExtensionRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_extension_parse_n(b, child.span, domain)
end

fun rest{n,o,l,c,i:nat | o + l <= n; 6 + 2 * c <= l; i <= c}{f:int}{kind:int} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    expected: OtLookupKind(kind),
    count: int(c),
    i: int(i),
    floor: int(f)
): Option_vt(OtError) =
    if i >= count then
        None_vt()
    else
        case+ entry(b, s, domain, count, i, floor) of
        | ~ExtensionRejected(e) => Some_vt(e)
        | ~ExtensionAccepted(v) =>
            if ine(ot_lookup_kind_code(v.action), ot_lookup_kind_code(expected)) then
                Some_vt(ot_error(OtFormat(), v.span))
            else
                rest(b, s, domain, expected, count, i + 1, floor)

implement ot_extension_lookup_validate_n(b, s, domain, count, floor) =
    if count = 0 then
        None_vt()
    else (
        case+ entry(b, s, domain, count, 0, floor) of
        | ~ExtensionRejected(e) => Some_vt(e)
        | ~ExtensionAccepted(v) => rest(b, s, domain, v.action, count, 1, floor)
    )

(* The public face: a negative count, rows outside the span or a floor outside [rows, length]
   are rejected before any read. *)
fun validate_bound{n:nat}{kind:int}(
    b: !BufN(n),
    s0: OtSpan,
    domain: OtLayoutDomain(kind),
    count: int,
    floor: int
): Option_vt(OtError) = let
    val n = airlock_int(count)
    val s = ot_span_lift(s0)
    val f = airlock_int(floor)
in
    if n < 0 then let
        val () = println!("event=ot_extension_lookup status=rejected reason=negative_count")
    in
        Some_vt(ot_error(OtBounds(), s0))
    end else if not(ot_span_in(bufn_len(b), s)) then
        Some_vt(ot_error(OtBounds(), s0))
    else if 6 + 2 * n > s.length then
        Some_vt(ot_error(OtBounds(), s0))
    else if f < 6 + 2 * n then
        Some_vt(ot_error(OtBounds(), s0))
    else if f > s.length then
        Some_vt(ot_error(OtBounds(), s0))
    else
        ot_extension_lookup_validate_n(b, s, domain, n, f)
end

implement ot_extension_lookup_validate(b, s, domain, count, floor) =
    validate_bound(b, s, domain, count, floor)
