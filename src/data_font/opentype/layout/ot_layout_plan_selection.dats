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

(* The feature indices of the language system lie inside its span (6 + 2*count <= length): each is a
   proven read and a uint16. It is checked against the feature count (ot_language_work_n
   did too); a violation answers false so the selection is rejected. *)
fun select
    {nb,m:nat}
    {fo,fl,fh,fc,o,l,cnt,i,r,f,c:nat |
        fo + fl <= m;
        fh <= 4;
        fc <= 65535;
        o + l <= m;
        o + l <= SZ_MAX;
        m <= nb;
        cnt <= 65535;
        6 + 2 * cnt <= l;
        i + r == cnt;
        f <= c
    }
    .<r>.
(
    r: int(r),
    b: !BufN(nb),
    fs: OtSpanAt(fo, fl),
    fh: int(fh),
    fc: int(fc),
    ls: OtSpanAt(o, l),
    cnt: int(cnt),
    set: !OtFeatureSet,
    flags: !BufN(c),
    features: int(f),
    i: int(i)
):<1> bool =
    if r = 0 then
        true
    else let
        val raw = ot_u16_at(b, ls, 6 + 2 * i)
        val tag = ot_record_tag_at{nb,m}(b, @{span = fs, header = fh, count = fc}, raw)
    in
        if ot_feature_set_contains(set, tag) then (
            if raw < features then let
                val () = bufn_set(flags, raw, 1)
            in
                select{nb,m}(r - 1, b, fs, fh, fc, ls, cnt, set, flags, features, i + 1)
            end else
                false
        ) else
            select{nb,m}(r - 1, b, fs, fh, fc, ls, cnt, set, flags, features, i + 1)
    end

(* One flag byte per feature; one spare byte keeps an empty table allocated. *)
fn flag_store{f:nat}(f: int(f)):<1> [c:nat | f <= c] BufN(c) =
    if f = 0 then bufn_make(1) else bufn_make(f)

fn language_flags{nb,m:nat}{f,c,o,l:nat | o + l <= m; o + l <= SZ_MAX; m <= nb; f <= c}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    ls: OtSpanAt(o, l),
    set: !OtFeatureSet,
    flags: !BufN(c),
    f: int(f)
):<1> bool =
    if ls.length < 6 then
        false
    else let
        val cnt = ot_u16_at(b, ls, 4)
    in
        if 6 + 2 * cnt > ls.length then
            false
        else let
            val fs = fr.span
            val fh = fr.header
            val fc = fr.count
        in
            select{nb,m}(cnt, b, fs, fh, fc, ls, cnt, set, flags, f, 0)
        end
    end

(* One flag byte per feature; one spare byte keeps an empty table allocated. *)
fn flag_store{f:nat}(f: int(f)):<1> [c:nat | f <= c] BufN(c) =
    if f = 0 then bufn_make(1) else bufn_make(f)

fn language_selected{nb,m:nat}{f,c:nat | m <= nb; f <= c}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    language: OtPlanLanguageOf(m),
    set: !OtFeatureSet,
    flags: !BufN(c),
    f: int(f)
):<1> bool = let
    val cap = bufn_capacity(b)
in
    case+ language.kind of
    | PlanLanguageDefault() => true
    | PlanLanguagePresent() => let
            val l = ot_language_info_in{nb,m}(b, language.span)
            val ls = l.span
        in
            language_flags{nb,m}(b, fr, ls, set, flags, f)
        end
end

fn selected_flags{nb,m:nat}{f:nat | m <= nb; f <= 65535}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    language: OtPlanLanguageOf(m),
    set: !OtFeatureSet,
    f: int(f)
):<1> OtFeatureSelectionRead = let
    val [c:int] flags = flag_store(f)
    val ok = language_selected{nb,m}(b, fr, language, set, flags, f)
in
    if ok then
        SelectionAccepted(OtFeatureSelection(flags, f))
    else let
        val () = bufn_free(flags)
    in
        SelectionRejected()
    end
end

fn requested_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    language: OtPlanLanguageOf(m),
    set: !OtFeatureSet
):<1> OtFeatureSelectionRead = let
    val head = fr
in
    selected_flags{nb,m}(b, fr, language, set, head.count)
end

implement ot_plan_selection_requested{nb,m}(b, features, language, set) =
    requested_bound{nb,m}(b, features, language, set)

fn require{nb,m:nat}{f,c:nat | m <= nb; f <= c}(
    b: !BufN(nb),
    language: OtPlanLanguageOf(m),
    flags: !BufN(c),
    f: int(f)
):<1> bool =
    case+ language.kind of
    | PlanLanguageDefault() => true
    | PlanLanguagePresent() => let
            val l = ot_language_info_in{nb,m}(b, language.span)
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

fn selection_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    language: OtPlanLanguageOf(m),
    set: !OtFeatureSet
):<1> OtFeatureSelectionRead =
    case+ requested_bound{nb,m}(b, fr, language, set) of
    | ~SelectionRejected() => SelectionRejected()
    | ~SelectionAccepted(selected) => let
            val+ OtFeatureSelection(flags, f) = selected
            val ok = require{nb,m}(b, language, flags, f)
        in
            if ok then
                SelectionAccepted(selected)
            else let
                val () = ot_plan_selection_dispose(selected)
            in
                SelectionRejected()
            end
        end

implement ot_plan_selection{nb,m}(b, features, language, set) =
    selection_bound{nb,m}(b, features, language, set)

implement ot_plan_selection_dispose(selected) = let
    val+ ~OtFeatureSelection(flags, f) = selected
in
    bufn_free(flags)
end

(* The reference work of one feature: its lookup indices and its own record. *)
fn feature_work{nb,m:nat}{i:nat | m <= nb; i <= 65535}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    i: int(i)
):<1> [e:nat | e <= 65536] int(e) = let
    val feature = ot_feature_at_in{nb,m}(b, fr, i)
    val count = feature.count
in
    count + 1
end

(* Nothing for a feature that was not selected. *)
fn selected_work{nb,m:nat}{c,i:nat | m <= nb; i < c; i <= 65535}(
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    flags: !BufN(c),
    i: int(i)
):<1> [e:nat | e <= 65536] int(e) =
    if bufn_get(flags, i) = 0 then
        0
    else
        feature_work{nb,m}(b, fr, i)

(* Feature i < f holds from the invariant i + n = f. The total is kept under the work budget:
   a feature whose reference work does not fit what is left answers ~1 (over the budget). *)
fun cost
    {nb,m:nat}
    {n,f,i,c,t:nat | m <= nb; i + n == f; f <= c; f <= 65535; t <= OT_WORK_MAX}
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    flags: !BufN(c),
    all: int(f),
    i: int(i),
    total: int(t)
):<1> [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r) =
    if n = 0 then
        total
    else let
        val extra = selected_work{nb,m}(b, fr, flags, i)
        val budget: int(OT_WORK_MAX) = OT_WORK_BUDGET
        val room: [q:nat | q <= OT_WORK_MAX] int(q) = budget - total
    in
        if room < extra then
            ~1
        else
            cost{nb,m}(n - 1, b, fr, flags, all, i + 1, total + extra)
    end

implement ot_plan_reference_cost{nb,m}(b, features, selected) = let
    val+ OtFeatureSelection(flags, f) = selected
in
    cost{nb,m}(f, b, features, flags, f, 0, 0)
end
