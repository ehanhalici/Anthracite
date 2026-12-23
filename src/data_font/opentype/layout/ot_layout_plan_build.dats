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
staload "data_font/opentype/layout/ot_layout_work.sats"

(* offsets[i] for i < l into cursors[i]: i + n = l. *)
fun copy{c1,c2,l,i,n:nat | l <= 65535; 4 * (l + 1) <= c1; 4 * l <= c2; i + n == l} .<n>. (
    n: int(n),
    source: !BufN(c1),
    output: !BufN(c2),
    lookups: int(l),
    i: int(i)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(output, i, bufn_get32(source, i))
    in
        copy(n - 1, source, output, lookups, i + 1)
    end

(* n words; one spare byte keeps an empty table allocated. *)
fn words_store{n:nat | n <= 65536}(n: int(n)):<1> [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

(* The planned lookups in ascending order, each with its owner words start .. start+count of m.
   There are at most as many as lookups, a uint16. *)
datavtype OtPlanEntries(m:int) =
      {k:nat | k <= 65535} PlanEntries(m) of (int(k), list_vt(OtPlanEntry(m), k))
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
    n: int(k),
    xs: list_vt(OtPlanEntry(m), k)
):<!wrt> OtPlanEntries(m) =
    if i <= 0 then
        PlanEntries(n, xs)
    else let
        val j = i - 1
        val here = bufn_get32(counts, j)
    in
        if here <= 0 then
            entries(j, all, counts, offsets, m, n, xs)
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
                    n + 1,
                    list_vt_cons(@{lookup = j, start = start, count = stop - start}, xs)
                )
        end
    end

(* Counts and prefix sums come from the same edge traversal, so they agree; a disagreement
   rejects the table (OtFormat) after releasing the work tables. *)
fn reject_plan{kind:int}{f:nat}{c1,c2,c5,m:nat | m <= OT_WORK_MAX}{lo:addr}(
    span: OtSpan,
    counts: BufN(c1),
    offsets: BufN(c2),
    owners: arrayptr(OtPlanOwner(f), lo, m),
    m: int(m),
    cursors: BufN(c5)
):<1> OtPlanReadAt(kind, f) = let
    val () = bufn_free(counts)
    and () = bufn_free(offsets)
    and () = mem_array_free(owners, i2sz(m))
    val () = bufn_free(cursors)
in
    PlanRejected(ot_error(OtFormat(), span))
end

fn assemble{kind:int}{f,m:nat | m <= OT_WORK_MAX}{lo:addr}(
    span: OtSpan,
    entries: OtPlanEntries(m),
    owners: arrayptr(OtPlanOwner(f), lo, m),
    m: int(m)
):<1> OtPlanReadAt(kind, f) =
    case+ entries of
    | ~PlanEntriesBad() => let
            val () = mem_array_free(owners, i2sz(m))
        in
            PlanRejected(ot_error(OtFormat(), span))
        end
    | ~PlanEntries(n, xs) => let
            val rows = mem_array_make_list_vt<OtPlanEntry(m)>(n, xs)
        in
            PlanAccepted(OtStagePlan(rows, owners, n, m))
        end

fun filled
    {kind:int}
    {f:nat}
    {l,m,c1,c2:nat | l <= 65535; 4 * l <= c1; 4 * (l + 1) <= c2; m <= OT_WORK_MAX}
    {lo:addr}
(
    span: OtSpan,
    counts: BufN(c1),
    offsets: BufN(c2),
    owners: arrayptr(OtPlanOwner(f), lo, m),
    l: int(l),
    m: int(m)
):<1> OtPlanReadAt(kind, f) = let
    val rows = entries(l, l, counts, offsets, m, 0, list_vt_nil())
    val () = bufn_free(counts)
    and () = bufn_free(offsets)
in
    assemble(span, rows, owners, m)
end

fn sized
    {nb,im,f:nat | im <= nb; f > 0}
    {kind:int}
    {l,c1,m:nat | l <= 65535; 4 * l <= c1; m <= OT_WORK_MAX}
(
    b: !BufN(nb),
    fr: OtRecordFitAt(im, f),
    span: OtSpan,
    selected: !OtFeatureSelection(f),
    l: int(l),
    counts: BufN(c1),
    m: int(m)
):<1> OtPlanReadAt(kind, f) = let
    val offsets = words_store(l + 1)
    val owners = mem_array_make_elt<OtPlanOwner(f)>(i2sz(m), 0)
    val cursors = words_store(l)
    val checked = ot_plan_prefix(counts, offsets, l)
in
    if checked != m then
        reject_plan(span, counts, offsets, owners, m, cursors)
    else let
        val () = copy(l, offsets, cursors, l, 0)
        val seen = words_store(l)
        val placed = ot_plan_fill{nb,im,f}(b, fr, selected, l, cursors, seen, owners, m)
        val () = bufn_free(seen)
        and () = bufn_free(cursors)
    in
        if placed then
            filled(span, counts, offsets, owners, l, m)
        else let
            val () = bufn_free(counts)
            and () = bufn_free(offsets)
            and () = mem_array_free(owners, i2sz(m))
        in
            PlanRejected(ot_error(OtFormat(), span))
        end
    end
end

fn build_sized{nb,im,f:nat | im <= nb; f > 0}{kind:int}{l:nat | l <= 65535}(
    b: !BufN(nb),
    fr: OtRecordFitAt(im, f),
    span: OtSpan,
    selected: !OtFeatureSelection(f),
    l: int(l)
):<1> OtPlanReadAt(kind, f) = let
    val counts = words_store(l)
    val seen = words_store(l)
    val total = ot_plan_count_edges{nb,im,f}(b, fr, selected, l, counts, seen)
    val () = bufn_free(seen)
in
    if total < 0 then let
        val () = bufn_free(counts)
    in
        PlanRejected(ot_error(OtFormat(), span))
    end else
        sized{nb,im,f}{kind}(b, fr, span, selected, l, counts, total)
end

(* The plan of a table with no feature: no lookup and no owner. *)
fn featureless{kind:int}():<1> OtPlanReadAt(kind, 0) = let
    val rows = mem_array_make_list_vt<OtPlanEntry(0)>(0, list_vt_nil())
    val owners = mem_array_make_list_vt<OtPlanOwner(0)>(0, list_vt_nil())
in
    PlanAccepted(OtStagePlan(rows, owners, 0, 0))
end

fn built{nb,im,f:nat | im <= nb}{kind:int}{l:nat | l <= 65535}(
    b: !BufN(nb),
    fr: OtRecordFitAt(im, f),
    span: OtSpan,
    selected: !OtFeatureSelection(f),
    l: int(l)
):<1> OtPlanReadAt(kind, f) =
    if fr.count > 0 then
        build_sized{nb,im,f}{kind}(b, fr, span, selected, l)
    else
        featureless{kind}()

fn finish{nb,im,f:nat | im <= nb}{kind:int}{l:nat | l <= 65535}(
    b: !BufN(nb),
    fr: OtRecordFitAt(im, f),
    span: OtSpan,
    count: int(l),
    selection: OtFeatureSelection(f),
    cost: [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
):<1> OtPlanReadAt(kind, f) =
    if cost < 0 then let
        val () = ot_plan_selection_dispose(selection)
    in
        PlanRejected(ot_error(OtCapacity(), span))
    end else let
        val result = built{nb,im,f}{kind}(b, fr, span, selection, count)
        val () = ot_plan_selection_dispose(selection)
    in
        result
    end

fn picked{nb,im,f:nat | im <= nb}{kind:int}{l:nat | l <= 65535}(
    b: !BufN(nb),
    fr: OtRecordFitAt(im, f),
    span: OtSpan,
    count: int(l),
    read: OtFeatureSelectionRead(f)
):<1> OtPlanReadAt(kind, f) =
    case+ read of
    | ~SelectionRejected() => PlanRejected(ot_error(OtFormat(), span))
    | ~SelectionAccepted(selection) => let
            val cost = ot_plan_reference_cost{nb,im,f}(b, fr, selection)
        in
            finish{nb,im,f}{kind}(b, fr, span, count, selection, cost)
        end

(* The language system lies inside the table's own span (it lies inside the image by its type). The
   conditions are the differences of the offsets: both are naturals, so no sum is formed. *)
fn language_inside{o,l,io,il:nat}(sp: OtSpanAt(o, l), ip: OtSpanAt(io, il)):<> bool =
    if sp.offset < ip.offset then
        false
    else let
        val skipped = sp.offset - ip.offset
    in
        if skipped > ip.length then
            false
        else
            sp.length <= ip.length - skipped
    end

(* A present language system lies inside the table and passes the language system validation. *)
fn present_language{nb,m:nat | m <= nb}{io,il,o,l:nat | io + il <= m; o + l <= m; 6 <= l}(
    b: !BufN(nb),
    features: natLte(65535),
    ip: OtSpanAt(io, il),
    sp: OtSpanAt(o, l)
):<1> Option_vt(OtError) =
    if not(language_inside(sp, ip)) then
        Some_vt(ot_error(OtBounds(), sp))
    else let
        var remaining: WorkLeft = OT_WORK_BUDGET
    in
        ot_language_present_work_n(b, sp, features, remaining)
    end

(* Which features a stage plan selects: all requested ones and the required feature, or only the
   requested ones (later script stages). Nullary constructors: no allocation. *)
datatype OtPlanAim =
      AimAll
    | AimRequested

fn aimed{nb,im,f:nat | im <= nb}{kind:int}{l:nat | l <= 65535}(
    b: !BufN(nb),
    fr: OtRecordFitAt(im, f),
    span: OtSpan,
    count: int(l),
    language: OtPlanLanguageOf(im),
    set: !OtFeatureSet,
    aim: OtPlanAim
):<1> OtPlanReadAt(kind, f) =
    case+ aim of
    | AimAll() =>
        picked{nb,im,f}{kind}(b, fr, span, count, ot_plan_selection{nb,im,f}(b, fr, language, set))
    | AimRequested() => picked{nb,im,f}{kind}(
            b,
            fr,
            span,
            count,
            ot_plan_selection_requested{nb,im,f}(b, fr, language, set)
        )

(* A missing language system selects with the default features; one outside its script, or a present one
   outside the table or failing its validation, rejects the plan. *)
fn staged{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableAt(kind, m, f),
    language: OtLanguageOf(m),
    set: !OtFeatureSet,
    aim: OtPlanAim
):<1> OtPlanReadAt(kind, f) = let
    val info = ot_layout_table_info(table)
    val fr = info.features
    val ip = info.span
    val count = info.lookupCount
    val sp = language.span
in
    case+ language.kind of
    | LanguageMissing() => let
            val chosen: OtPlanLanguageOf(m) = @{kind = PlanLanguageDefault(), span = sp}
        in
            aimed{nb,m,f}{kind}(b, fr, ip, count, chosen, set, aim)
        end
    | LanguageOutside() => PlanRejected(ot_error(OtBounds(), sp))
    | LanguagePresent() =>
        case+ present_language{nb,m}(b, fr.count, ip, sp) of
        | ~Some_vt(e) => PlanRejected(e)
        | ~None_vt() => let
                val present: OtPlanLanguageOf(m) = @{kind = PlanLanguagePresent(), span = sp}
            in
                aimed{nb,m,f}{kind}(b, fr, ip, count, present, set, aim)
            end
end

implement ot_stage_plan_of{kind}{nb,m,f}(b, table, language, set) =
    staged{kind}{nb,m,f}(b, table, language, set, AimAll())

implement ot_stage_plan_requested_of{kind}{nb,m,f}(b, table, language, set) =
    staged{kind}{nb,m,f}(b, table, language, set, AimRequested())
