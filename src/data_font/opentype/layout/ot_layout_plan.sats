staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
datavtype OtPlanRead(kind:int) = {n,m:nat} PlanAccepted(kind) of OtStagePlan(kind,n,m) | PlanRejected(kind) of OtError
fun ot_stage_plan{kind:int}(b: !Buf,table: !OtLayoutTable(kind,0),language: OtChild,set: !OtFeatureSet): OtPlanRead(kind)
fun ot_stage_plan_in{kind:int}{nb:nat}(b: !BufN(nb),table: !OtLayoutTable(kind,0),language: OtChild,set: !OtFeatureSet): OtPlanRead(kind)
(* Later script stages select only explicitly requested features. The script
   scheduler assigns the required feature to one stage, not every stage. *)
fun ot_stage_plan_requested{kind:int}(b: !Buf,table: !OtLayoutTable(kind,0),language: OtChild,set: !OtFeatureSet): OtPlanRead(kind)
fun ot_stage_plan_requested_in{kind:int}{nb:nat}(b: !BufN(nb),table: !OtLayoutTable(kind,0),language: OtChild,set: !OtFeatureSet): OtPlanRead(kind)
fun ot_plan_lookup_count{kind:int}{n,m:nat}(plan: !OtStagePlan(kind,n,m)): int(n)
fun ot_plan_owner_count{kind:int}{n,m:nat}(plan: !OtStagePlan(kind,n,m)): int(m)
fun ot_plan_lookup{kind:int}{n,m,i:nat | i < n}(plan: !OtStagePlan(kind,n,m),index: int(i)): [k:nat] int(k)
(* The owner words of entry i are start .. start+count of the owner table. *)
fun ot_plan_row{kind:int}{n,m,i:nat | i < n}(plan: !OtStagePlan(kind,n,m),index: int(i)): [s,c:nat | s+c <= m] @(int(s),int(c))
(* The feature index owning slot start+at of the owner table. ~1 only if the stored word is
   negative, which the plan builder never writes: it is logged and the caller skips the slot. *)
fun ot_plan_owner{kind:int}{n,m,s,j:nat | s+j < m}(plan: !OtStagePlan(kind,n,m),start: int(s),at: int(j)): [r:int | r >= ~1] int(r)
(* Number of feature owners of entry i, as the row count proven against the owner table. *)
fun ot_plan_feature_count{kind:int}{n,m,i:nat | i < n}(plan: !OtStagePlan(kind,n,m),index: int(i)): [c:nat | c <= m] int(c)
fun ot_plan_dispose{kind:int}{n,m:nat}(plan: OtStagePlan(kind,n,m)): void
fun ot_layout_dispose{kind:int}(table: OtLayoutTable(kind,0)): void
