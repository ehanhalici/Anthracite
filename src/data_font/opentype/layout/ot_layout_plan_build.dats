#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"

(* offsets[i] for i < l into cursors[i]: i + n = l. *)
fun copy{c1,c2,l,i,n:nat | l <= 65535; 4 * (l + 1) <= c1; 4 * l <= c2; i + n == l} .<n>. (
    n: int(n),
    source: !BufN(c1),
    output: !BufN(c2),
    lookups: int(l),
    i: int(i)
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(output, i, bufn_get32(source, i))
    in
        copy(n - 1, source, output, lookups, i + 1)
    end

(* n words; one spare byte keeps an empty table allocated. *)
fun words_store{n:nat | n <= 65536}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

(* The planned lookups in ascending order, each with its owner words start .. start+count of m.
   There are at most as many as lookups, a uint16. *)
datavtype OtPlanEntries(m:int) =
      {k:nat | k <= 65535} PlanEntries(m) of list_vt(OtPlanEntry(m), k)
    | PlanEntriesBad(m)

(* Walk the lookups downwards so the list comes out ascending. The prefix sums are data
   written by the same traversal as the counts; each present lookup's span is parsed once
   against the owner table size m here, and the entry carries it as a type fact. *)
fun entries
    {c1,c2,l,m,i,k:nat | l <= 65535; 4 * l <= c1; 4 * (l + 1) <= c2; i <= l; k + i <= l}
    .<i>.
(
    i: int(i),
    all: int(l),
    counts: !BufN(c1),
    offsets: !BufN(c2),
    m: int(m),
    xs: list_vt(OtPlanEntry(m), k)
): OtPlanEntries(m) =
    if i <= 0 then
        PlanEntries(xs)
    else let
        val j = i - 1
        val here = bufn_get32(counts, j)
    in
        if here <= 0 then
            entries(j, all, counts, offsets, m, xs)
        else let
            val start = bufn_get32(offsets, j)
            val stop = bufn_get32(offsets, j + 1)
        in
            if start < 0 then let
                val () = list_vt_free(xs)
            in
                PlanEntriesBad()
            end else if start > stop then let
                val () = list_vt_free(xs)
            in
                PlanEntriesBad()
            end else if stop > m then let
                val () = list_vt_free(xs)
            in
                PlanEntriesBad()
            end else
                entries(
                    j,
                    all,
                    counts,
                    offsets,
                    m,
                    list_vt_cons(@{lookup = j, start = start, count = stop - start}, xs)
                )
        end
    end

(* Counts and prefix sums come from the same edge traversal, so they agree; a disagreement
   rejects the table (OtFormat) after releasing the work tables. *)
fun reject_plan{kind:int}{c1,c2,c5,m:nat | m <= OT_WORK_MAX}{lo:addr}(
    info: &OtLayoutInfo,
    counts: BufN(c1),
    offsets: BufN(c2),
    owners: arrayptr(OtPlanOwner, lo, m),
    m: int(m),
    cursors: BufN(c5)
): OtPlanRead(kind) = let
    val () = bufn_free(counts)
    and () = bufn_free(offsets)
    and () = mem_array_free(owners, i2sz(m))
    val () = bufn_free(cursors)
in
    PlanRejected(ot_error(OtFormat(), info.span))
end

fun assemble{kind:int}{m:nat | m <= OT_WORK_MAX}{lo:addr}(
    info: &OtLayoutInfo,
    entries: OtPlanEntries(m),
    owners: arrayptr(OtPlanOwner, lo, m),
    m: int(m)
): OtPlanRead(kind) =
    case+ entries of
    | ~PlanEntriesBad() => let
            val () = mem_array_free(owners, i2sz(m))
        in
            PlanRejected(ot_error(OtFormat(), info.span))
        end
    | ~PlanEntries(xs) => let
            val n = list_vt_length(xs)
            val rows = mem_array_make_list_vt<OtPlanEntry(m)>(n, xs)
        in
            PlanAccepted(OtStagePlan(rows, owners, n, m))
        end

fun filled
    {kind:int}
    {l,m,c1,c2:nat | l <= 65535; 4 * l <= c1; 4 * (l + 1) <= c2; m <= OT_WORK_MAX}
    {lo:addr}
(
    info: &OtLayoutInfo,
    counts: BufN(c1),
    offsets: BufN(c2),
    owners: arrayptr(OtPlanOwner, lo, m),
    l: int(l),
    m: int(m)
): OtPlanRead(kind) = let
    val rows = entries(l, l, counts, offsets, m, list_vt_nil())
    val () = bufn_free(counts)
    and () = bufn_free(offsets)
in
    assemble(info, rows, owners, m)
end

fun sized{nb:nat}{kind:int}{l,c1,m:nat | l <= 65535; 4 * l <= c1; m <= OT_WORK_MAX}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection,
    l: int(l),
    counts: BufN(c1),
    m: int(m)
): OtPlanRead(kind) = let
    val offsets = words_store(l + 1)
    val owners = mem_array_make_elt<OtPlanOwner>(i2sz(m), 0)
    val cursors = words_store(l)
    val checked = ot_plan_prefix(counts, offsets, l)
in
    if checked != m then
        reject_plan(info, counts, offsets, owners, m, cursors)
    else let
        val () = copy(l, offsets, cursors, l, 0)
        val seen = words_store(l)
        val placed = ot_plan_fill(b, info, selected, l, cursors, seen, owners, m)
        val () = bufn_free(seen)
        and () = bufn_free(cursors)
    in
        if placed then
            filled(info, counts, offsets, owners, l, m)
        else let
            val () = bufn_free(counts)
            and () = bufn_free(offsets)
            and () = mem_array_free(owners, i2sz(m))
        in
            PlanRejected(ot_error(OtFormat(), info.span))
        end
    end
end

fun build_sized{nb:nat}{kind:int}{l:nat | l <= 65535}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection,
    l: int(l)
): OtPlanRead(kind) = let
    val counts = words_store(l)
    val seen = words_store(l)
    val total = ot_plan_count_edges(b, info, selected, l, counts, seen)
    val () = bufn_free(seen)
in
    if total < 0 then let
        val () = bufn_free(counts)
    in
        PlanRejected(ot_error(OtFormat(), info.span))
    end else
        sized(b, info, selected, l, counts, total)
end

fun build{nb:nat}{kind:int}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection
): OtPlanRead(kind) = let
    val l = info.lookupCount
in
    build_sized(b, info, selected, l)
end

fun finish{nb:nat}{kind:int}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selection: OtFeatureSelection,
    cost: [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
): OtPlanRead(kind) =
    if cost < 0 then let
        val () = ot_plan_selection_dispose(selection)
    in
        PlanRejected(ot_error(OtCapacity(), info.span))
    end else let
        val result: OtPlanRead(kind) = build(b, info, selection)
        val () = ot_plan_selection_dispose(selection)
    in
        result
    end

fun picked{nb:nat}{kind:int}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    read: OtFeatureSelectionRead
): OtPlanRead(kind) =
    case+ read of
    | ~SelectionRejected() => PlanRejected(ot_error(OtFormat(), info.span))
    | ~SelectionAccepted(selection) => let
            val cost = ot_plan_reference_cost(b, info, selection)
        in
            finish(b, info, selection, cost)
        end

fun selected{nb:nat}{kind:int}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet
): OtPlanRead(kind) = picked(b, info, ot_plan_selection(b, info, language, set))

fun requested{nb:nat}{kind:int}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet
): OtPlanRead(kind) = picked(b, info, ot_plan_selection_requested(b, info, language, set))

(* The language system lies inside the image and inside the table's own span. *)
fun language_inside{nb:nat}(b: !BufN(nb), info: &OtLayoutInfo, span: OtSpan): bool = let
    val m = bufn_len(b)
    val sp = ot_span_lift(span)
    val ip = ot_span_lift(info.span)
in
    if not(ot_span_in(m, sp)) then
        false
    else if not(ot_span_in(m, ip)) then
        false
    else if sp.offset < ip.offset then
        false
    else if sp.offset > ip.offset + ip.length then
        false
    else
        sp.length <= (ip.offset + ip.length) - sp.offset
end

fun validate_language{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild
): Option_vt(OtError) =
    case+ language.kind of
    | ChildMissing() => None_vt()
    | ChildInvalid() => Some_vt(ot_error(OtBounds(), language.span))
    | ChildPresent() =>
        if not(language_inside(b, info, language.span)) then
            Some_vt(ot_error(OtBounds(), language.span))
        else let
            val fr = info.features
        in
            ot_language_validate(b, language.span, fr.count)
        end

implement ot_stage_plan(b, table, language, set) = let
    var info: OtLayoutInfo = ot_layout_info(table)
in
    case+ validate_language(b, info, language) of
    | ~Some_vt(e) => PlanRejected(e)
    | ~None_vt() => selected(b, info, language, set)
end

implement ot_stage_plan_requested(b, table, language, set) = let
    var info: OtLayoutInfo = ot_layout_info(table)
in
    case+ validate_language(b, info, language) of
    | ~Some_vt(e) => PlanRejected(e)
    | ~None_vt() => requested(b, info, language, set)
end
