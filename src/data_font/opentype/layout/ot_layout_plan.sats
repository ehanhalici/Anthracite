staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The plan of a table of f features, or the reason there is none. *)
datavtype OtPlanReadAt(kind:int,f:int) =
      {n,m,f:nat} PlanAccepted(kind, f) of OtStagePlanAt(kind, n, m, f)
    | PlanRejected(kind, f) of OtError

vtypedef OtPlanRead(kind:int) = [f:nat] OtPlanReadAt(kind, f)

(* The table was parsed over the first m bytes of an image and is read with an image of nb >= m bytes: its
   spans and the language system (a child of the same m bytes) are inside the image, so the plan reads them
   with no bind. *)
fun ot_stage_plan_of{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableAt(kind, m, f),
    language: OtLanguageOf(m),
    set: !OtFeatureSet
):<1> OtPlanReadAt(kind, f)
(* Later script stages select only explicitly requested features. The script
   scheduler assigns the required feature to one stage, not every stage. *)
fun ot_stage_plan_requested_of{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableAt(kind, m, f),
    language: OtLanguageOf(m),
    set: !OtFeatureSet
):<1> OtPlanReadAt(kind, f)
fun ot_plan_lookup_count{kind:int}{n,m,f:nat}(
    plan: !OtStagePlanAt(kind, n, m, f)
):<> [n <= SZ_MAX] int(n)
fun ot_plan_lookup{kind:int}{n,m,f,i:nat | i < n}(
    plan: !OtStagePlanAt(kind, n, m, f),
    index: int(i)
):<> natLte(65535)
(* The owner words of entry i are start .. start+count of the owner table. *)
fun ot_plan_row{kind:int}{n,m,f,i:nat | i < n}(
    plan: !OtStagePlanAt(kind, n, m, f),
    index: int(i)
):<> [s,c:nat | s + c <= m] @(int(s), int(c))
(* The feature owning slot start+at of the owner table: a row of the feature list by the table's element
   type. *)
fun ot_plan_owner{kind:int}{n,m,f,s,j:nat | s + j < m}(
    plan: !OtStagePlanAt(kind, n, m, f),
    start: int(s),
    at: int(j)
):<> OtPlanOwner(f)
(* Number of feature owners of entry i, as the row count proven against the owner table. *)
fun ot_plan_feature_count{kind:int}{n,m,f,i:nat | i < n}(
    plan: !OtStagePlanAt(kind, n, m, f),
    index: int(i)
):<> [c:nat | c <= m] int(c)
fun ot_plan_dispose{kind:int}{n,m,f:nat}(plan: OtStagePlanAt(kind, n, m, f)):<1> void
