staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
fun arabic_mark_step(state: ArabicMarkState,ccc: int,modifier: bool): ArabicMarkStep
fun arabic_mark_role_code(role: ArabicMarkRole): [r:nat | r < 4] int(r)
fun arabic_mark_role_of(code: int): ArabicMarkRole
fun arabic_mark_unit(source: !ScalarText,index: int): ArabicMarkUnit
fun arabic_mark_store(source: !ScalarText,index: int,unit: ArabicMarkUnit): void
fun arabic_mark_initialize{p:nat}(permutation: !BufN(p),count: int): void
(* counts: one word per mark role (4 roles), so every role is a proven slot. *)
viewtypedef ArabicRoleCounts = BufN(16)
fun arabic_mark_groups{r,p:nat}(data: !NormalizationData,mcm: !PropertyMap(9),source: !ScalarText,
  roles: !BufN(r),permutation: !BufN(p),counts: !ArabicRoleCounts): void
fun arabic_mark_permute{p:nat}(source: !ScalarText,permutation: !BufN(p)): void
fun arabic_mark_classify{r,p:nat}(data: !NormalizationData,mcm: !PropertyMap(9),source: !ScalarText,
  roles: !BufN(r),permutation: !BufN(p),counts: !ArabicRoleCounts,start: int,finish: int): void
