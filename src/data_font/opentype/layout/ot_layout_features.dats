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
staload "data_font/opentype/layout/ot_layout_records.sats"
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/features/ot_feature_params.sats"

(* The head is read once the span holds it, the count is kept once the span holds the indices. *)
fn info_at{nb,o,l:nat | o + l <= nb; o + l <= SZ_MAX}(
    b: !BufN(nb),
    s: OtSpanAt(o, l)
):<1> OtFeatureInfoOf(o + l) =
    if s.length < 4 then
        @{kind = FeatureOutside(), span = s, count = 0}
    else let
        val count = ot_u16_at(b, s, 2)
    in
        if 4 + 2 * count > s.length then
            @{kind = FeatureOutside(), span = s, count = 0}
        else
            @{kind = FeaturePresent(), span = s, count = count}
    end

implement ot_feature_at_in{nb,m}{f,i}(b, features, index) = let
    val cap = bufn_capacity(b)
    val child = ot_record_child_n(b, features, index)
in
    info_at(b, child.span)
end

(* The lookup indices lie inside the span (4 + 2*count <= length): each is a proven read. *)
fun indices_valid
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 4 + 2 * c <= l; i <= c}
    .<c-i>.
(b: !BufN(n), s: OtSpanAt(o, l), count: int(c), i: int(i), lookups: natLte(65535)):<1> bool =
    if i >= count then
        true
    else if ot_u16_at(b, s, 4 + 2 * i) >= lookups then
        false
    else
        indices_valid(b, s, count, i + 1, lookups)

fn feature_params_check{n:nat}(
    b: !BufN(n),
    tag: OtTag,
    params: OtChildOf(n)
):<1> Option_vt(OtError) =
    case+ ot_feature_params_parse_n(b, tag, params) of
    | ~FeatureParamsRejected(e) => Some_vt(e)
    | ~FeatureParamsAccepted(params) => let
            val () = ot_feature_params_dispose(params)
        in
            None_vt()
        end

(* The lookup indices of a feature whose parameters lie in the table, then the parameters themselves. *)
fn feature_body_check{n,o,l,c:nat | o + l <= n; o + l <= SZ_MAX; 4 + 2 * c <= l; c <= 65535}(
    b: !BufN(n),
    tag: OtTag,
    s: OtSpanAt(o, l),
    count: int(c),
    parameters: OtChildSzOf(n),
    lookups: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if not(ot_layout_charge(remaining, count + 1)) then
        Some_vt(ot_error(OtCapacity(), s))
    else if not(indices_valid(b, s, count, 0, lookups)) then
        Some_vt(ot_error(OtReference(), s))
    else
        feature_params_check(b, tag, parameters)

fn feature_validate{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    tag: OtTag,
    s: OtSpanAt(o, l),
    lookups: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if s.length < 4 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 2)
        val parameters = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 0), 4 + 2 * count)
    in
        if 4 + 2 * count > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else
            case+ parameters.kind of
            | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
            | ChildMissing() => feature_body_check(b, tag, s, count, parameters, lookups, remaining)
            | ChildPresent() => feature_body_check(b, tag, s, count, parameters, lookups, remaining)
    end

fun validate
    {n,o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h <= 4; c <= 65535; h + 6 * c <= l; i <= c}
    .<c-i>.
(
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    i: int(i),
    lookups: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) = let
    val cap = bufn_capacity(b)
    val cap = bufn_capacity(b)
in
    if i >= r.count then
        None_vt()
    else let
        val child = ot_record_child_n(b, r, i)
        val tag = ot_record_tag_n(b, r, i)
    in
        case+ feature_validate(b, tag, child.span, lookups, remaining) of
        | ~Some_vt(e) => Some_vt(e)
        | ~None_vt() => validate(b, r, i + 1, lookups, remaining)
    end
end

staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"

implement ot_features_work_n(b, info, remaining) = let
    val cap = bufn_capacity(b)
    val r = info.features
in
    if not(ot_layout_charge(remaining, r.count)) then
        RecordsWorkRejected(ot_error(OtCapacity(), r.span))
    else if not(ot_records_fit(r)) then
        RecordsWorkRejected(ot_error(OtOrder(), r.span))
    else
        case+ ot_records_repeated_n(b, r) of
        | ~Some_vt(e) => RecordsWorkRejected(e)
        | ~None_vt() => (
                case+ validate(b, r, 0, info.lookupCount, remaining) of
                | ~Some_vt(e) => RecordsWorkRejected(e)
                | ~None_vt() => (
                        case+ ot_feature_variations_validate_n(b, info, remaining) of
                        | ~Some_vt(e) => RecordsWorkRejected(e)
                        | ~None_vt() => RecordsWorkDone()
                    )
            )
end

implement ot_features_work{n}(b, info, remaining) =
    case+ ot_layout_info_bind{n}(b, info) of
    | ~None_vt() => Some_vt(ot_error(OtBounds(), info.features.span))
    | ~Some_vt(bound) => (
            case+ ot_features_work_n(b, bound, remaining) of
            | ~RecordsWorkRejected(e) => Some_vt(e)
            | ~RecordsWorkDone() => None_vt()
        )

implement ot_features_validate{n}(b, info) = let
    var remaining: WorkLeft = OT_WORK_BUDGET
in
    ot_features_work(b, info, remaining)
end
