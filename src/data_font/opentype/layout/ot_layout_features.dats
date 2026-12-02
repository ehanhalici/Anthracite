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

fun info_at{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l)): OtFeatureInfo =
    if s.length < 4 then let
        val () = println!("event=ot_feature status=rejected reason=feature_outside_image")
    in
        @{
            span = s,
            count = 0,
            parameters = @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
        }
    end else let
        val count = ot_u16n(b, s, 2)
    in
        @{
            span = s,
            count = count,
            parameters = ot_optional_child(s, ot_u16n(b, s, 0), 4 + 2 * count)
        }
    end

implement ot_feature_info(b, s0) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        info_at(b, s)
    else let
        val () = println!("event=ot_feature status=rejected reason=feature_outside_image")
    in
        @{
            span = s0,
            count = 0,
            parameters = @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
        }
    end
end

implement ot_feature_at_in(b, info, index) = let
    val child = ot_record_child_at(b, info.features, index)
in
    ot_feature_info(b, child.span)
end

(* The lookup indices lie inside the span (4 + 2*count <= length): each is a proven read. *)
fun indices_valid{n,o,l,c,i:nat | o + l <= n; c <= 65535; 4 + 2 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    lookups: natLte(65535)
): bool =
    if i >= count then
        true
    else if ot_u16n(b, s, 4 + 2 * i) >= lookups then
        false
    else
        indices_valid(b, s, count, i + 1, lookups)

fun feature_params_check{n:nat}(b: !BufN(n), tag: OtTag, params: OtChildOf(n)): Option_vt(OtError) =
    case+ ot_feature_params_parse_n(b, tag, params) of
    | ~FeatureParamsRejected(e) => Some_vt(e)
    | ~FeatureParamsAccepted(params) => let
            val () = ot_feature_params_dispose(params)
        in
            None_vt()
        end

fun feature_validate{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    tag: OtTag,
    s: OtSpanAt(o, l),
    lookups: natLte(65535),
    remaining: &int >> _
): Option_vt(OtError) =
    if s.length < 4 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 2)
        val parameters = ot_child_n{n,o,l}(s, ot_u16n(b, s, 0), 4 + 2 * count)
    in
        if 4 + 2 * count > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_child_valid(parameters)) then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, count + 1)) then
            Some_vt(ot_error(OtCapacity(), s))
        else if not(indices_valid(b, s, count, 0, lookups)) then
            Some_vt(ot_error(OtReference(), s))
        else
            feature_params_check(b, tag, parameters)
    end

fun validate{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    i: int(i),
    lookups: natLte(65535),
    remaining: &int >> _
): Option_vt(OtError) =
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

staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"

implement ot_features_work_n(b, info, remaining) = let
    val r = info.features
in
    if not(ot_layout_charge(remaining, r.count)) then
        Some_vt(ot_error(OtCapacity(), r.span))
    else if not(ot_records_fit(r)) then
        Some_vt(ot_error(OtOrder(), r.span))
    else if not(ot_records_repeated_n(b, r)) then
        Some_vt(ot_error(OtOrder(), r.span))
    else
        case+ validate(b, r, 0, info.lookupCount, remaining) of
        | ~Some_vt(e) => Some_vt(e)
        | ~None_vt() => ot_feature_variations_validate_n(b, info, remaining)
end

implement ot_features_work{n}(b, info, remaining) =
    case+ ot_layout_info_bind{n}(b, info) of
    | ~None_vt() => Some_vt(ot_error(OtBounds(), info.features.span))
    | ~Some_vt(bound) => ot_features_work_n(b, bound, remaining)

implement ot_features_validate{n}(b, info) = let
    var remaining: int = OT_WORK_BUDGET
in
    ot_features_work(b, info, remaining)
end
