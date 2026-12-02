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
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"

(* The feature indices of the language system lie inside its span (6 + 2*count <= length): each is
   a proven read and a uint16. It is checked against the feature count (ot_language_validate
   did too); a violation answers false so the selection is rejected. *)
fun select
    {nb,o,l,cnt,i,r,f,c:nat | o + l <= nb; cnt <= 65535; 6 + 2 * cnt <= l; i + r == cnt; f <= c}
    .<r>.
(
    r: int(r),
    b: !BufN(nb),
    info: &OtLayoutInfo,
    ls: OtSpanAt(o, l),
    cnt: int(cnt),
    set: !OtFeatureSet,
    flags: !BufN(c),
    features: int(f),
    i: int(i)
): bool =
    if r = 0 then
        true
    else let
        val raw = ot_u16n(b, ls, 6 + 2 * i)
        val tag = ot_record_tag_at(b, info.features, raw)
    in
        if ot_feature_set_contains(set, tag) then (
            if raw < features then let
                val () = bufn_set(flags, raw, 1)
            in
                select(r - 1, b, info, ls, cnt, set, flags, features, i + 1)
            end else
                false
        ) else
            select(r - 1, b, info, ls, cnt, set, flags, features, i + 1)
    end

(* One flag byte per feature; one spare byte keeps an empty table allocated. *)
fun flag_store{f:nat}(f: int(f)): [c:nat | f <= c] BufN(c) =
    if f = 0 then bufn_make(1) else bufn_make(f)

fun language_flags{nb,f,c:nat | f <= c}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    l: OtLanguageInfo,
    set: !OtFeatureSet,
    flags: !BufN(c),
    f: int(f)
): bool = let
    val ls = ot_span_lift(l.span)
in
    if not(ot_span_in(bufn_len(b), ls)) then
        false
    else if ls.length < 6 then
        false
    else let
        val cnt = ot_u16n(b, ls, 4)
    in
        if 6 + 2 * cnt > ls.length then
            false
        else
            select(cnt, b, info, ls, cnt, set, flags, f, 0)
    end
end

fun selected_flags{nb,f:nat | f <= 65535}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet,
    f: int(f)
): OtFeatureSelectionRead = let
    val [c:int] flags = flag_store(f)
    val ok: bool =
        case+ language.kind of
        | ChildMissing() => true
        | ChildInvalid() => true
        | ChildPresent() =>
            language_flags(b, info, ot_language_info_in(b, language.span), set, flags, f)
in
    if ok then
        SelectionAccepted(OtFeatureSelection(flags, f))
    else let
        val () = bufn_free(flags)
    in
        SelectionRejected()
    end
end

fun requested_bound{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet
): OtFeatureSelectionRead = let
    val fr = info.features
in
    selected_flags(b, info, language, set, fr.count)
end

implement ot_plan_selection_requested(b, info, language, set) =
    requested_bound(b, info, language, set)

fun require{nb,f,c:nat | f <= c}(
    b: !BufN(nb),
    language: OtChild,
    flags: !BufN(c),
    f: int(f)
): bool =
    case+ language.kind of
    | ChildMissing() => true
    | ChildInvalid() => true
    | ChildPresent() => let
            val l = ot_language_info_in(b, language.span)
            val required = l.required
        in
            if required.found then (
                if required.index < f then let
                    val () = bufn_set(flags, required.index, 1)
                in
                    true
                end else
                    false
            ) else
                true
        end

fun selection_bound{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet
): OtFeatureSelectionRead =
    case+ requested_bound(b, info, language, set) of
    | ~SelectionRejected() => SelectionRejected()
    | ~SelectionAccepted(selected) => let
            val+ OtFeatureSelection(flags, f) = selected
            val ok = require(b, language, flags, f)
        in
            if ok then
                SelectionAccepted(selected)
            else let
                val () = ot_plan_selection_dispose(selected)
            in
                SelectionRejected()
            end
        end

implement ot_plan_selection(b, info, language, set) = selection_bound(b, info, language, set)

implement ot_plan_selection_dispose(selected) = let
    val+ ~OtFeatureSelection(flags, f) = selected
in
    bufn_free(flags)
end

(* The reference work of one feature: its lookup indices and its own record. *)
fun feature_work{nb,i:nat | i <= 65535}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    i: int(i)
): [e:nat | e <= 65536] int(e) = let
    val feature = ot_feature_at_in(b, info, i)
    val count = feature.count
in
    count + 1
end

(* Nothing for a feature that was not selected. *)
fun selected_work{nb,c,i:nat | i < c; i <= 65535}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    flags: !BufN(c),
    i: int(i)
): [e:nat | e <= 65536] int(e) =
    if bufn_get(flags, i) = 0 then
        0
    else
        feature_work(b, info, i)

(* Feature i < f holds from the invariant i + n = f. The total is kept under the work budget:
   a feature whose reference work does not fit what is left answers ~1 (over the budget). *)
fun cost{nb,n,f,i,c,t:nat | i + n == f; f <= c; f <= 65535; t <= OT_WORK_MAX} .<n>. (
    n: int(n),
    b: !BufN(nb),
    info: &OtLayoutInfo,
    flags: !BufN(c),
    all: int(f),
    i: int(i),
    total: int(t)
): [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r) =
    if n = 0 then
        total
    else let
        val extra = selected_work(b, info, flags, i)
        val budget: int(OT_WORK_MAX) = OT_WORK_BUDGET
        val room: [q:nat | q <= OT_WORK_MAX] int(q) = budget - total
    in
        if room < extra then
            ~1
        else
            cost(n - 1, b, info, flags, all, i + 1, total + extra)
    end

implement ot_plan_reference_cost(b, info, selected) = let
    val+ OtFeatureSelection(flags, f) = selected
in
    cost(f, b, info, flags, f, 0, 0)
end
