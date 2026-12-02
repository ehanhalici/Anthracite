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

fun ot_plan_selection{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet
): OtFeatureSelectionRead
fun ot_plan_selection_requested{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    language: OtChild,
    set: !OtFeatureSet
): OtFeatureSelectionRead
fun ot_plan_selection_dispose(selected: OtFeatureSelection): void
(* Reference work of the selected features. ~1 means over OT_WORK_BUDGET: the plan is rejected. *)
fun ot_plan_reference_cost{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection
): [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
(* l lookups: counts and seen hold l words, offsets l+1 words, owners m slots.
   The total of owner edges; ~1 means a selected feature names a lookup outside the table, or a
   count that does not fit its budget: the plan is rejected. *)
fun ot_plan_count_edges{c1,c2,l:nat | l <= 65535; 4 * l <= c1; 4 * l <= c2}{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection,
    lookups: int(l),
    counts: !BufN(c1),
    seen: !BufN(c2)
): [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
(* The prefix sum of the counts; ~1 if a count does not fit the budget, so it never equals a valid
   total. *)
fun ot_plan_prefix{c1,c2,l:nat | l <= 65535; 4 * l <= c1; 4 * (l + 1) <= c2}(
    counts: !BufN(c1),
    offsets: !BufN(c2),
    n: int(l)
): [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)
fun ot_plan_fill
    {c1,c2,l,m:nat | l <= 65535; 4 * l <= c1; 4 * l <= c2; m <= OT_WORK_MAX}
    {lo:addr}
    {nb:nat}
(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !OtFeatureSelection,
    lookups: int(l),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner, lo, m),
    capacity: int(m)
): bool
