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

fn action_of{kind:int}(
    domain: OtLayoutDomain(kind),
    raw: natLte(65535)
):<> Option_vt(OtLookupKind(kind)) =
    case+ domain of
    | OtSubstitution() =>
        if raw = 7 then
            None_vt()
        else
            ot_lookup_kind_of(domain, raw)
    | OtPositioning() =>
        if raw = 9 then
            None_vt()
        else
            ot_lookup_kind_of(domain, raw)

fn target{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 8 <= l}{kind:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    action: OtLookupKind(kind)
):<1> OtExtensionRead(kind) = let
    val child = ot_child_at{n,o,l}(s, ot_u32_at(b, s, 4), 8)
in
    case+ child.kind of
    | ChildMissing() => ExtensionRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => ExtensionRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        if child.span.length < 2 then
            ExtensionRejected(ot_error(OtBounds(), child.span))
        else
            ExtensionAccepted(@{span = child.span, action = action})
end

implement ot_extension_parse_n(b, s, domain) = let
    val cap = bufn_capacity(b)
in
    if s.length < 8 then
        ExtensionRejected(ot_error(OtBounds(), s))
    else if ot_u16_at(b, s, 0) != 1 then
        ExtensionRejected(ot_error(OtFormat(), s))
    else
        case+ action_of(domain, ot_u16_at(b, s, 2)) of
        | ~None_vt() => ExtensionRejected(ot_error(OtFormat(), s))
        | ~Some_vt(action) => target(b, s, action)
end

fn parse_bound{n:nat}{kind:int}(
    b: !BufN(n),
    s0: OtSpan,
    domain: OtLayoutDomain(kind)
):<1> OtExtensionRead(kind) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_extension_parse_n(b, s, domain)
    else
        ExtensionRejected(ot_error(OtBounds(), s0))
end

implement ot_extension_parse(b, s, domain) = parse_bound(b, s, domain)
