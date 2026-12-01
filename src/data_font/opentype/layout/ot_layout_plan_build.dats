#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"

(* offsets[i] for i < l into cursors[i]: i + n = l. *)
fun copy{c1,c2,l,i,n:nat | 4 * (l + 1) <= c1; 4 * l <= c2; i + n == l} .<n>. (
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
fun words_store{n:nat}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

(* The planned lookups in ascending order, each with its owner words start .. start+count of m. *)
datavtype OtPlanEntries(m:int) =
      {k:nat} PlanEntries(m) of list_vt(OtPlanEntry(m), k)
    | PlanEntriesBad(m)

(* Walk the lookups downwards so the list comes out ascending. The prefix sums are data
   written by the same traversal as the counts; each present lookup's span is parsed once
   against the owner table size m here, and the entry carries it as a type fact. *)
fun entries{c1,c2,l,m,i,k:nat | 4 * l <= c1; 4 * (l + 1) <= c2; i <= l} .<i>. (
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
        if ile(here, 0) then
            entries(j, all, counts, offsets, m, xs)
        else let
            val start = airlock_int(bufn_get32(offsets, j))
            val stop = airlock_int(bufn_get32(offsets, j + 1))
        in
            if start >= 0 then (
                if start <= stop then (
                    if stop <= m then
                        entries(
                            j,
                            all,
                            counts,
                            offsets,
                            m,
                            list_vt_cons(@{lookup = j, start = start, count = stop - start}, xs)
                        )
                    else let
                        val () = list_vt_free(xs)
                    in
                        PlanEntriesBad()
                    end
                ) else let
                    val () = list_vt_free(xs)
                in
                    PlanEntriesBad()
                end
            ) else let
                val () = list_vt_free(xs)
            in
                PlanEntriesBad()
            end
        end
    end

(* Counts and prefix sums come from the same edge traversal, so they agree; a disagreement
   rejects the table (OtFormat) after releasing the work tables. *)
fun reject_plan{kind:int}{c1,c2,c4,c5:nat}(
    info: &OtLayoutInfo,
    counts: BufN(c1),
    offsets: BufN(c2),
    owners: BufN(c4),
    cursors: BufN(c5)
): OtPlanRead(kind) = let
    val () = bufn_free(counts)
    and () = bufn_free(offsets)
    and () = bufn_free(owners)
    val () = bufn_free(cursors)
in
    PlanRejected(ot_error(OtFormat(), info.span))
end

fun assemble{kind:int}{m,c:nat | 4 * m <= c}(
    info: &OtLayoutInfo,
    entries: OtPlanEntries(m),
    owners: BufN(c),
    m: int(m)
): OtPlanRead(kind) =
    case+ entries of
    | ~PlanEntriesBad() => let
            val () = bufn_free(owners)
        in
            PlanRejected(ot_error(OtFormat(), info.span))
        end
    | ~PlanEntries(xs) => let
            val n = list_vt_length(xs)
            val rows = mem_array_make_list_vt<OtPlanEntry(m)>(n, xs)
        in
            PlanAccepted(OtStagePlan(rows, owners, n, m))
        end

fun filled{kind:int}{l,m,c1,c2,c3:nat | 4 * l <= c1; 4 * (l + 1) <= c2; 4 * m <= c3}(
    info: &OtLayoutInfo,
    counts: BufN(c1),
    offsets: BufN(c2),
    owners: BufN(c3),
    l: int(l),
    m: int(m)
): OtPlanRead(kind) = let
    val rows = entries(l, l, counts, offsets, m, list_vt_nil())
    val () = bufn_free(counts)
    and () = bufn_free(offsets)
in
    assemble(info, rows, owners, m)
end

fun sized{nb:nat}{kind:int}{l,c1,m:nat | 4 * l <= c1}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection,
    l: int(l),
    counts: BufN(c1),
    m: int(m)
): OtPlanRead(kind) = let
    val total = m
    val offsets = words_store(l + 1)
    val owners = words_store(m)
    val cursors = words_store(l)
    val checked = ot_plan_prefix(counts, offsets, l)
in
    if ine(checked, total) then
        reject_plan(info, counts, offsets, owners, cursors)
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
            and () = bufn_free(owners)
        in
            PlanRejected(ot_error(OtFormat(), info.span))
        end
    end
end

fun build_sized{nb:nat}{kind:int}{l:nat}(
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
    val l = airlock_int(info.lookupCount)
in
    if l >= 0 then
        build_sized(b, info, selected, l)
    else let
        val () = println!("event=ot_plan status=rejected reason=negative_lookup_count")
    in
        PlanRejected(ot_error(OtFormat(), info.span))
    end
end

fun finish{nb:nat}{kind:int}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selection: OtFeatureSelection,
    cost: int
): OtPlanRead(kind) =
    if ilt(cost, 0) then let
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

fun validate_language{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild
): Option_vt(OtError) =
    case+ language.kind of
    | ChildMissing() => None_vt()
    | ChildInvalid() => Some_vt(ot_error(OtBounds(), language.span))
    | ChildPresent() => let
            val span = language.span
        in
            if not(ot_span_valid(b, span))
                orelse ilt(span.offset, info.span.offset)
                orelse igt(span.offset, iadd(info.span.offset, info.span.length))
                orelse igt(span.length, isub(iadd(info.span.offset, info.span.length), span.offset))
            then
                Some_vt(ot_error(OtBounds(), span))
            else
                ot_language_validate(b, span, info.features.count)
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
