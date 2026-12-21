#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"

implement ot_lookup_header_floor(h) =
    if h.flags.useMarkSet then
        8 + 2 * h.count
    else
        6 + 2 * h.count

(* The lookup header proven inside the image: the subtable count and the mark-set index are
   proven reads once the offsets (and the mark-set field) fit the span. *)
fn flagged{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    a: OtLookupKind(kind),
    f: OtLookupFlags
):<1> OtLookupHeaderRead(kind) = let
    val count = ot_u16_at(b, s, 4)
in
    if f.useMarkSet then (
        if 8 + 2 * count > s.length then
            LookupHeaderRejected(ot_error(OtBounds(), s))
        else
            LookupHeaderAccepted(@{
                span = s,
                action = a,
                flags = f,
                count = count,
                markSet = ot_u16_at(b, s, 6 + 2 * count)
            })
    ) else if 6 + 2 * count > s.length then
        LookupHeaderRejected(ot_error(OtBounds(), s))
    else
        LookupHeaderAccepted(@{span = s, action = a, flags = f, count = count, markSet = 0})
end

fn action{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    a: OtLookupKind(kind)
):<1> OtLookupHeaderRead(kind) =
    case+ ot_lookup_flags_at(ot_u16_at(b, s, 2)) of
    | ~FlagsRejected(reason) => LookupHeaderRejected(ot_error(reason, s))
    | ~FlagsAccepted(f) => flagged(b, s, a, f)

implement ot_lookup_header_parse_n(b, s, domain) = let
    val cap = bufn_capacity(b)
in
    if s.length < 6 then
        LookupHeaderRejected(ot_error(OtBounds(), s))
    else
        case+ ot_lookup_kind_of(domain, ot_u16_at(b, s, 0)) of
        | ~None_vt() => LookupHeaderRejected(ot_error(OtUnsupported(), s))
        | ~Some_vt(a) => action(b, s, a)
end

fn parse_bound{kind:int}{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    domain: OtLayoutDomain(kind)
):<1> OtLookupHeaderRead(kind) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_lookup_header_parse_n(b, s, domain)
    else
        LookupHeaderRejected(ot_error(OtBounds(), s0))
end

implement ot_lookup_header_parse(b, s, domain) = parse_bound(b, s, domain)

fn subtable_unbound{n:nat}():<1> OtChildOf(n) = let
    val () = println!("event=ot_lookup_header status=rejected reason=subtable_offset_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The offset word i of a span inside the image, once the word lies inside the span. *)
fn subtable_child{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    floor: Nat,
    i: natLte(65535)
):<1> OtChildOf(n) =
    if 6 + 2 * i + 2 > s.length then
        subtable_unbound{n}()
    else
        ot_child_at{n,o,l}(s, ot_u16_at(b, s, 6 + 2 * i), floor)

implement ot_lookup_subtable_child_in{n}(b, span, floor, i) = let
    val cap = bufn_capacity(b)
    val s = ot_span_lift(span)
in
    if ot_span_in(bufn_len(b), s) then
        subtable_child(b, s, floor, i)
    else
        subtable_unbound{n}()
end
