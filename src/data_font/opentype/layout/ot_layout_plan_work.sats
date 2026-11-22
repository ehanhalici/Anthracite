staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
(* One flag byte per feature record: f features in a table of c >= f bytes. *)
datavtype OtFeatureSelection = {f,c:nat | f <= c} OtFeatureSelection of (BufN(c),int(f))
(* A feature index outside the feature table rejects the selection. *)
datavtype OtFeatureSelectionRead = SelectionAccepted of OtFeatureSelection | SelectionRejected
fun ot_plan_selection(b: !Buf,info: OtLayoutInfo,language: OtChild,set: !OtFeatureSet): OtFeatureSelectionRead
fun ot_plan_selection_requested(b: !Buf,info: OtLayoutInfo,language: OtChild,set: !OtFeatureSet): OtFeatureSelectionRead
fun ot_plan_selection_dispose(selected: OtFeatureSelection): void
fun ot_plan_reference_cost(b: !Buf,info: OtLayoutInfo,selected: !OtFeatureSelection): int
(* l lookups: counts and seen hold l words, offsets l+1 words, owners m words. *)
fun ot_plan_count_edges{c1,c2,l:nat | 4*l <= c1; 4*l <= c2}(b: !Buf,info: OtLayoutInfo,selected: !OtFeatureSelection,
  lookups: int(l),counts: !BufN(c1),seen: !BufN(c2)): int
fun ot_plan_prefix{c1,c2,l:nat | 4*l <= c1; 4*(l+1) <= c2}(counts: !BufN(c1),offsets: !BufN(c2),n: int(l)): int
fun ot_plan_fill{c1,c2,c3,l,m:nat | 4*l <= c1; 4*l <= c2; 4*m <= c3}(b: !Buf,info: OtLayoutInfo,selected: !OtFeatureSelection,
  lookups: int(l),cursors: !BufN(c1),seen: !BufN(c2),owners: !BufN(c3),capacity: int(m)): bool
