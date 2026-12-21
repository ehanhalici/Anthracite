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
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"

(* The subtable offsets lie below floor <= length, so each is a proven read. A subtable that is
   missing, outside the lookup or shorter than its two-byte format is a bounds error of the lookup. *)
fun subtables
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 6 + 2 * c <= l; i <= c}
    {f:int}
    .<c-i>.
(b: !BufN(n), s: OtSpanAt(o, l), count: int(c), i: int(i), floor: int(f)):<1> Option_vt(OtError) =
    if i >= count then
        None_vt()
    else let
        val child = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 6 + 2 * i), floor)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), s))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
        | ChildPresent() =>
            if child.span.length < 2 then
                Some_vt(ot_error(OtBounds(), s))
            else
                subtables(b, s, count, i + 1, floor)
    end

fun checked
    {kind:int}
    {n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 6 + 2 * c <= l}
    {f:int | 6 + 2 * c <= f; f <= l}
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    action: OtLookupKind(kind),
    f: OtLookupFlags,
    count: int(c),
    floor: int(f),
    set: natLte(65535),
    caps: OtGdefCapabilities,
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if not(ot_layout_charge(remaining, count + 1)) then
        Some_vt(ot_error(OtCapacity(), s))
    else if not(ot_lookup_dependencies(f, set, caps)) then
        Some_vt(ot_error(OtReference(), s))
    else
        case+ subtables(b, s, count, 0, floor) of
        | ~Some_vt(e) => Some_vt(e)
        | ~None_vt() => ot_lookup_extension_validate_n(b, s, action, count, floor)

fn flagged{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    action: OtLookupKind(kind),
    f: OtLookupFlags,
    caps: OtGdefCapabilities,
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) = let
    val count = ot_u16_at(b, s, 4)
in
    if f.useMarkSet then (
        if 8 + 2 * count > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else
            checked(
                b,
                s,
                action,
                f,
                count,
                8 + 2 * count,
                ot_u16_at(b, s, 6 + 2 * count),
                caps,
                remaining
            )
    ) else if 6 + 2 * count > s.length then
        Some_vt(ot_error(OtBounds(), s))
    else
        checked(b, s, action, f, count, 6 + 2 * count, 0, caps, remaining)
end

fn lookup{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if s.length < 6 then
        Some_vt(ot_error(OtBounds(), s))
    else
        case+ ot_lookup_kind_of(domain, ot_u16_at(b, s, 0)) of
        | ~None_vt() => Some_vt(ot_error(OtFormat(), s))
        | ~Some_vt(action) =>
            case+ ot_lookup_flags_at(ot_u16_at(b, s, 2)) of
            | ~FlagsRejected(reason) => Some_vt(ot_error(reason, s))
            | ~FlagsAccepted(f) => flagged(b, s, action, f, caps, remaining)

fun lookups
    {kind:int}
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; i <= c}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    i: int(i),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if i >= count then
        None_vt()
    else let
        val child = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 2 + 2 * i), 2 + 2 * count)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), s))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
        | ChildPresent() =>
            case+ lookup(b, child.span, domain, caps, remaining) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() => lookups(b, s, count, domain, caps, i + 1, remaining)
    end

implement ot_lookups_work_n{kind}{n,lo,ll,lc}(b, s, count, domain, caps, remaining) = let
    val cap = bufn_capacity(b)
in
    if 2 + 2 * count > s.length then
        LookupsWorkRejected(ot_error(OtBounds(), s))
    else if not(ot_layout_charge(remaining, count)) then
        LookupsWorkRejected(ot_error(OtCapacity(), s))
    else
        case+ lookups(b, s, count, domain, caps, 0, remaining) of
        | ~Some_vt(e) => LookupsWorkRejected(e)
        | ~None_vt() => LookupsWorkDone()
end

(* The public face: the stored descriptor is bound to the image once (spans and counts). *)
implement ot_lookups_work{kind}{n}(b, info, domain, caps, remaining) =
    case+ ot_layout_info_bind{n}(b, info) of
    | ~None_vt() => Some_vt(ot_error(OtBounds(), info.lookups))
    | ~Some_vt(bound) => (
            case+ ot_lookups_work_n{kind}(
                b,
                bound.lookups,
                bound.lookupCount,
                domain,
                caps,
                remaining
            ) of
            | ~LookupsWorkRejected(e) => Some_vt(e)
            | ~LookupsWorkDone() => None_vt()
        )
