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
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"

staload "data_font/opentype/layout/ot_layout_header.sats"

fun languages
    {n,o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h <= 4; c <= 65535; h + 6 * c <= l; i <= c}
    .<c-i>.
(
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    i: int(i),
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if i >= r.count then
        None_vt()
    else let
        val child = ot_record_child_n(b, r, i)
    in
        case+ ot_language_work_n(b, child.span, features, remaining) of
        | ~Some_vt(e) => Some_vt(e)
        | ~None_vt() => languages(b, r, i + 1, features, remaining)
    end

fn default_language
    {n,o,l,h,c:nat | o + l <= n; o + l <= SZ_MAX; h <= 4; c <= 65535; h + 6 * c <= l; 4 <= h}
(
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    tag: OtTag,
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) = let
    val child = ot_child_at{n,o,l}(r.span, ot_u16_at(b, r.span, 0), 4 + 6 * r.count)
    val default = ot_tag_default()
in
    case+ child.kind of
    | ChildInvalid() => Some_vt(ot_error(OtBounds(), r.span))
    | ChildMissing() =>
        if ieq(tag.code, default.code) then
            Some_vt(ot_error(OtReference(), r.span))
        else
            None_vt()
    | ChildPresent() => ot_language_work_n(b, child.span, features, remaining)
end

fn script{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    tag: OtTag,
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) =
    if s.length < 4 then
        Some_vt(ot_error(OtBounds(), s))
    else let
        val r = ot_record_head_n(b, s, 4)
    in
        if not(ot_layout_charge(remaining, r.count + 1)) then
            Some_vt(ot_error(OtCapacity(), s))
        else if not(ot_records_fit(r)) then
            Some_vt(ot_error(OtOrder(), s))
        else
            case+ ot_records_unique_n(b, r) of
            | ~Some_vt(e) => Some_vt(e)
            | ~None_vt() =>
                case+ default_language(b, r, tag, features, remaining) of
                | ~Some_vt(e) => Some_vt(e)
                | ~None_vt() => languages(b, r, 0, features, remaining)
    end

fun scripts
    {n,o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h <= 4; c <= 65535; h + 6 * c <= l; i <= c}
    .<c-i>.
(
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    i: int(i),
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) = let
    val cap = bufn_capacity(b)
in
    if i >= r.count then
        None_vt()
    else let
        val child = ot_record_child_n(b, r, i)
    in
        case+ script(b, child.span, ot_record_tag_n(b, r, i), features, remaining) of
        | ~Some_vt(e) => Some_vt(e)
        | ~None_vt() => scripts(b, r, i + 1, features, remaining)
    end
end

implement ot_scripts_work_n(b, r, features, remaining) = let
    val cap = bufn_capacity(b)
in
    if not(ot_layout_charge(remaining, r.count)) then
        ScriptsWorkRejected(ot_error(OtCapacity(), r.span))
    else if not(ot_records_fit(r)) then
        ScriptsWorkRejected(ot_error(OtOrder(), r.span))
    else
        case+ ot_records_unique_n(b, r) of
        | ~Some_vt(e) => ScriptsWorkRejected(e)
        | ~None_vt() => (
                case+ scripts(b, r, 0, features, remaining) of
                | ~Some_vt(e) => ScriptsWorkRejected(e)
                | ~None_vt() => ScriptsWorkDone()
            )
end

(* The stored descriptor is bound to the image once (spans and counts). *)
implement ot_scripts_work{n}(b, info, remaining) =
    case+ ot_layout_info_bind{n}(b, info) of
    | ~None_vt() => Some_vt(ot_error(OtBounds(), info.scripts.span))
    | ~Some_vt(bound) => (
            case+ ot_scripts_work_n(b, bound.scripts, bound.features.count, remaining) of
            | ~ScriptsWorkRejected(e) => Some_vt(e)
            | ~ScriptsWorkDone() => None_vt()
        )
