staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* One flag byte per feature record: f features in a table of c >= f bytes. *)
datavtype OtFeatureSelection =
    {f,c:nat | f <= c; f <= 65535} OtFeatureSelection of (BufN(c), int(f))

(* A feature index outside the feature table rejects the selection. *)
datavtype OtFeatureSelectionRead =
      SelectionAccepted of OtFeatureSelection
    | SelectionRejected

(* The language system a plan selects with: none (the default features only) or a present child
   inside the plan's table. An invalid child rejects the plan before any selection, so it has no
   case here. Nullary constructors: no allocation. *)
datatype OtPlanLanguageKind =
      PlanLanguageDefault
    | PlanLanguagePresent

typedef OtPlanLanguageOf(m:int) = [o,l:nat | o + l <= m] @{
    kind = OtPlanLanguageKind,
    span = OtSpanAt(o, l)
}

(* The tables of the plan are the first m bytes of the image the table was parsed from, read with an image
   of nb >= m bytes: every span the feature list and the language system name is inside it. *)
fun ot_plan_selection{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    features: OtRecordHeadOf(m),
    language: OtPlanLanguageOf(m),
    set: !OtFeatureSet
):<1> OtFeatureSelectionRead
fun ot_plan_selection_requested{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    features: OtRecordHeadOf(m),
    language: OtPlanLanguageOf(m),
    set: !OtFeatureSet
):<1> OtFeatureSelectionRead
fun ot_plan_selection_dispose(selected: OtFeatureSelection):<1> void
(* Reference work of the selected features. ~1 means over OT_WORK_BUDGET: the plan is rejected. *)
fun ot_plan_reference_cost{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    features: OtRecordHeadOf(m),
    selected: !OtFeatureSelection
):<1> [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
(* l lookups: counts and seen hold l words, offsets l+1 words, owners m slots.
   The total of owner edges; ~1 means a selected feature names a lookup outside the table, or a
   count that does not fit its budget: the plan is rejected. *)
fun ot_plan_count_edges{nb,m:nat | m <= nb}{c1,c2,l:nat | l <= 65535; 4 * l <= c1; 4 * l <= c2}(
    b: !BufN(nb),
    features: OtRecordHeadOf(m),
    selected: !OtFeatureSelection,
    lookups: int(l),
    counts: !BufN(c1),
    seen: !BufN(c2)
):<1> [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
(* The prefix sum of the counts; ~1 if a count does not fit the budget, so it never equals a valid
   total. *)
fun ot_plan_prefix{c1,c2,l:nat | l <= 65535; 4 * l <= c1; 4 * (l + 1) <= c2}(
    counts: !BufN(c1),
    offsets: !BufN(c2),
    n: int(l)
):<!wrt> [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
fun ot_plan_fill
    {nb,m:nat | m <= nb}
    {c1,c2,l,mm:nat | l <= 65535; 4 * l <= c1; 4 * l <= c2; mm <= OT_WORK_MAX}
    {lo:addr}
(
    b: !BufN(nb),
    features: OtRecordHeadOf(m),
    selected: !OtFeatureSelection,
    lookups: int(l),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner, lo, mm),
    capacity: int(mm)
):<1> bool
