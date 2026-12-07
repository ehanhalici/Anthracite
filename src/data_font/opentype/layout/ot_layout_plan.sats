staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

datavtype OtPlanRead(kind:int) =
      {n,m:nat} PlanAccepted(kind) of OtStagePlan(kind, n, m)
    | PlanRejected(kind) of OtError

(* The table was parsed over the first m bytes of an image and is read with an image of nb >= m bytes: its
   spans and the language system (a child of the same m bytes) are inside the image, so the plan reads them
   with no bind. *)
fun ot_stage_plan_of{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableOf(kind, m),
    language: OtChildOf(m),
    set: !OtFeatureSet
): OtPlanRead(kind)
(* Later script stages select only explicitly requested features. The script
   scheduler assigns the required feature to one stage, not every stage. *)
fun ot_stage_plan_requested_of{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableOf(kind, m),
    language: OtChildOf(m),
    set: !OtFeatureSet
): OtPlanRead(kind)
fun ot_plan_lookup_count{kind:int}{n,m:nat}(plan: !OtStagePlan(kind, n, m)): [n <= SZ_MAX] int(n)
fun ot_plan_owner_count{kind:int}{n,m:nat}(plan: !OtStagePlan(kind, n, m)): [m <= SZ_MAX] int(m)
fun ot_plan_lookup{kind:int}{n,m,i:nat | i < n}(
    plan: !OtStagePlan(kind, n, m),
    index: int(i)
): [k:nat] int(k)
(* The owner words of entry i are start .. start+count of the owner table. *)
fun ot_plan_row{kind:int}{n,m,i:nat | i < n}(
    plan: !OtStagePlan(kind, n, m),
    index: int(i)
): [s,c:nat | s + c <= m] @(int(s), int(c))
(* The feature index owning slot start+at of the owner table: a uint16 by the table's element type. *)
fun ot_plan_owner{kind:int}{n,m,s,j:nat | s + j < m}(
    plan: !OtStagePlan(kind, n, m),
    start: int(s),
    at: int(j)
): OtPlanOwner
(* Number of feature owners of entry i, as the row count proven against the owner table. *)
fun ot_plan_feature_count{kind:int}{n,m,i:nat | i < n}(
    plan: !OtStagePlan(kind, n, m),
    index: int(i)
): [c:nat | c <= m] int(c)
fun ot_plan_dispose{kind:int}{n,m:nat}(plan: OtStagePlan(kind, n, m)): void
