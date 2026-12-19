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
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"

fn entry
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 6 + 2 * c <= l; i < c}
    {f:int}
    {kind:int}
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    count: int(c),
    i: int(i),
    floor: int(f)
):<1> OtExtensionRead(kind) = let
    val child = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 6 + 2 * i), floor)
in
    case+ child.kind of
    | ChildMissing() => ExtensionRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => ExtensionRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_extension_parse_n(b, child.span, domain)
end

fun rest
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 6 + 2 * c <= l; i <= c}
    {f:int}
    {kind:int}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    expected: OtLookupKind(kind),
    count: int(c),
    i: int(i),
    floor: int(f)
):<1> Option_vt(OtError) =
    if i >= count then
        None_vt()
    else
        case+ entry(b, s, domain, count, i, floor) of
        | ~ExtensionRejected(e) => Some_vt(e)
        | ~ExtensionAccepted(v) =>
            if ot_lookup_kind_code(v.action) != ot_lookup_kind_code(expected) then
                Some_vt(ot_error(OtFormat(), v.span))
            else
                rest(b, s, domain, expected, count, i + 1, floor)

implement ot_extension_lookup_validate_n(b, s, domain, count, floor) = let
    val cap = bufn_capacity(b)
in
    if count = 0 then
        None_vt()
    else
        case+ entry(b, s, domain, count, 0, floor) of
        | ~ExtensionRejected(e) => Some_vt(e)
        | ~ExtensionAccepted(v) => rest(b, s, domain, v.action, count, 1, floor)
end

(* The rows must lie inside the span and the floor inside [rows, length]; otherwise the lookup
   is rejected before any read. *)
fn validate_bound{n:nat}{kind:int}(
    b: !BufN(n),
    s0: OtSpan,
    domain: OtLayoutDomain(kind),
    count: natLte(65535),
    floor: Sz
):<1> Option_vt(OtError) = let
    val s = ot_span_lift(s0)
in
    if not(ot_span_in(bufn_len(b), s)) then
        Some_vt(ot_error(OtBounds(), s0))
    else if 6 + 2 * count > s.length then
        Some_vt(ot_error(OtBounds(), s0))
    else if floor < 6 + 2 * count then
        Some_vt(ot_error(OtBounds(), s0))
    else if floor > s.length then
        Some_vt(ot_error(OtBounds(), s0))
    else
        ot_extension_lookup_validate_n(b, s, domain, count, floor)
end

implement ot_extension_lookup_validate_at(b, s, domain, count, floor) =
    validate_bound(b, s, domain, count, floor)

(* The floor of a caller that stores it as a plain number is lifted here and tested as a size. *)
implement ot_extension_lookup_validate(b, s, domain, count, floor) = let
    val f = airlock_int(floor)
in
    if f < 0 then
        Some_vt(ot_error(OtBounds(), s))
    else if f > SZ_MAX_VALUE then
        Some_vt(ot_error(OtBounds(), s))
    else
        validate_bound(b, s, domain, count, f)
end
