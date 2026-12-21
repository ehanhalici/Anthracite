#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

(* The header proven inside the image: the u32 record count is bounded by the span in the
   division form (no overflow), so every record read is a proven index; ~1 is a count that
   does not fit (the caller rejects the table with OtBounds). *)
fn parse_n{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> [c:int | c >= ~1; c < 0 || 8 + 8 * c <= l] int(c) =
    if span.length < 8 then
        ~1
    else let
        val count = ot_u32_at(b, span, 4)
    in
        if count < 0 then
            ~1
        else if count > (span.length - 8) / 8 then
            ~1
        else
            count
    end

fn parse_in{n:nat | n <= SZ_MAX}(b: !BufN(n), span: OtSpan):<1> OtFeatureVariationsRead = let
    val s = ot_span_lift(span)
in
    if not(ot_span_in(bufn_len(b), s)) then
        FeatureVariationsRejected(ot_error(OtBounds(), span))
    else if s.length < 8 then
        FeatureVariationsRejected(ot_error(OtBounds(), span))
    else if ine(ot_u16_at(b, s, 0), 1) orelse ine(ot_u16_at(b, s, 2), 0) then
        FeatureVariationsRejected(ot_error(OtFormat(), span))
    else let
        val count = parse_n(b, s)
    in
        if count >= 0 then
            FeatureVariationsAccepted(@{span = span, count = count})
        else
            FeatureVariationsRejected(ot_error(OtBounds(), span))
    end
end

(* The capacity of an image is at most SZ_MAX: the offset sums below add without a check. *)
implement ot_feature_variations_parse{n}(b, span) = let
    val cap = bufn_capacity(b)
in
    parse_in(b, span)
end

fun validate_lookups{n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 4 + 2 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    span: OtSpanAt(o, l),
    count: int(c),
    lookups: natLte(65535),
    i: int(i)
):<1> bool =
    if i >= count then
        true
    else let
        val idx = ot_u16_at(b, span, 4 + 2 * i)
    in
        if ige(idx, lookups) then
            false
        else
            validate_lookups(b, span, count, lookups, i + 1)
    end

fn validate_alt_feature{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    lookups: natLte(65535)
):<1> bool =
    if s.length < 4 then
        false
    else let
        val count = ot_u16_at(b, s, 2)
    in
        if s.length < 4 + 2 * count then
            false
        else
            validate_lookups(b, s, count, lookups, 0)
    end

(* Why a record of the table is rejected: the reason the chain of validators below passes up; the
   whole table is then reported with it as OtBounds (None_vt: valid). *)
viewtypedef OtFault = Option_vt(OtErrorReason)

fun validate_subst_records
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 6 + 6 * c <= l; i <= c}
    {f:int}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    features: natLte(65535),
    lookups: natLte(65535),
    floor: int(f),
    i: int(i)
):<1> OtFault =
    if i >= count then
        None_vt()
    else let
        val at = 6 + 6 * i
        val fidx = ot_u16_at(b, s, at)
        val alt = ot_child_at{n,o,l}(s, ot_u32_at(b, s, at + 2), floor)
    in
        if ige(fidx, features) then
            Some_vt(OtBounds())
        else
            case+ alt.kind of
            | ChildPresent() =>
                if validate_alt_feature(b, alt.span, lookups) then
                    validate_subst_records(b, s, count, features, lookups, floor, i + 1)
                else
                    Some_vt(OtBounds())
            | ChildMissing() => Some_vt(OtBounds())
            | ChildInvalid() => Some_vt(OtBounds())
    end

fn validate_subst_table{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    features: natLte(65535),
    lookups: natLte(65535)
):<1> OtFault =
    if s.length < 6 then
        Some_vt(OtBounds())
    else if ine(ot_u16_at(b, s, 0), 1) orelse ine(ot_u16_at(b, s, 2), 0) then
        Some_vt(OtBounds())
    else let
        val count = ot_u16_at(b, s, 4)
    in
        if s.length < 6 + 6 * count then
            Some_vt(OtBounds())
        else
            validate_subst_records(b, s, count, features, lookups, 6 + 6 * count, 0)
    end

(* Format 1: the filter values are signed 16-bit reads inside the 8-byte condition. *)
fn validate_condition{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> bool =
    if s.length < 8 then
        false
    else let
        val fmt = ot_u16_at(b, s, 0)
        val minVal = sfnt_s16_at(b, s.offset + 4)
        val maxVal = sfnt_s16_at(b, s.offset + 6)
    in
        ieq(fmt, 1) andalso ile(minVal, maxVal)
    end

fun validate_conditions
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 2 + 4 * c <= l; i <= c}
    {f:int}
    .<c-i>.
(b: !BufN(n), s: OtSpanAt(o, l), count: int(c), floor: int(f), i: int(i)):<1> OtFault =
    if i >= count then
        None_vt()
    else let
        val child = ot_child_at{n,o,l}(s, ot_u32_at(b, s, 2 + 4 * i), floor)
    in
        case+ child.kind of
        | ChildPresent() =>
            if validate_condition(b, child.span) then
                validate_conditions(b, s, count, floor, i + 1)
            else
                Some_vt(OtBounds())
        | ChildMissing() => Some_vt(OtBounds())
        | ChildInvalid() => Some_vt(OtBounds())
    end

fn validate_condition_set{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtFault =
    if s.length < 2 then
        Some_vt(OtBounds())
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if s.length < 2 + 4 * count then
            Some_vt(OtBounds())
        else
            validate_conditions(b, s, count, 2 + 4 * count, 0)
    end

fn cset_valid{n:nat | n <= SZ_MAX}(b: !BufN(n), cset: OtChildOf(n)):<1> OtFault =
    case+ cset.kind of
    | ChildMissing() => None_vt()
    | ChildInvalid() => Some_vt(OtBounds())
    | ChildPresent() => validate_condition_set(b, cset.span)

fn subst_valid{n:nat | n <= SZ_MAX}(
    b: !BufN(n),
    subst: OtChildOf(n),
    features: natLte(65535),
    lookups: natLte(65535)
):<1> OtFault =
    case+ subst.kind of
    | ChildPresent() => validate_subst_table(b, subst.span, features, lookups)
    | ChildMissing() => Some_vt(OtBounds())
    | ChildInvalid() => Some_vt(OtBounds())

fun validate_variation_records
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 8 + 8 * c <= l; i <= c}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    features: natLte(65535),
    lookups: natLte(65535),
    i: int(i)
):<1> Option_vt(OtError) = let
    val cap = bufn_capacity(b)
in
    if i >= count then
        None_vt()
    else let
        val at = 8 + 8 * i
        val floor = 8 + 8 * count
        val cset = ot_child_at{n,o,l}(s, ot_u32_at(b, s, at), floor)
        val subst = ot_child_at{n,o,l}(s, ot_u32_at(b, s, at + 4), floor)
    in
        case+ cset_valid(b, cset) of
        | ~Some_vt(reason) => Some_vt(ot_error(reason, s))
        | ~None_vt() =>
            case+ subst_valid(b, subst, features, lookups) of
            | ~Some_vt(reason) => Some_vt(ot_error(reason, s))
            | ~None_vt() => validate_variation_records(b, s, count, features, lookups, i + 1)
    end
end

fn validate_present{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    features: natLte(65535),
    lookups: natLte(65535)
):<1> Option_vt(OtError) =
    if s.length < 8 then
        Some_vt(ot_error(OtBounds(), s))
    else if ine(ot_u16_at(b, s, 0), 1) orelse ine(ot_u16_at(b, s, 2), 0) then
        Some_vt(ot_error(OtFormat(), s))
    else let
        val count = parse_n(b, s)
    in
        if count >= 0 then
            validate_variation_records(b, s, count, features, lookups, 0)
        else
            Some_vt(ot_error(OtBounds(), s))
    end

fn validate_child{n:nat | n <= SZ_MAX}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n)
):<1> Option_vt(OtError) = let
    val v = info.variations
in
    case+ v.kind of
    | ChildMissing() => None_vt()
    | ChildInvalid() => Some_vt(ot_error(OtBounds(), info.span))
    | ChildPresent() => validate_present(b, v.span, info.features.count, info.lookupCount)
end

(* The capacity of an image is at most SZ_MAX: the offset sums above add without a check. *)
implement ot_feature_variations_validate_n(b, info, remaining) = let
    val cap = bufn_capacity(b)
in
    validate_child(b, info)
end
