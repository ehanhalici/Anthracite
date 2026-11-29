staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"

fun arabic_mark_step(state: ArabicMarkState, ccc: int, modifier: bool): ArabicMarkStep
fun arabic_mark_role_code(role: ArabicMarkRole): [r:nat | r < 4] int(r)
fun arabic_mark_role_of(code: int): ArabicMarkRole
fun arabic_mark_unit{n,i:nat | i < n}(source: !ScalarTextOf(n), index: int(i)): ArabicMarkUnit
(* Stores the unit at index: the three scalar columns hold every index below the count. *)
fun arabic_mark_store{n,i:nat | i < n}(
    source: !ScalarTextOf(n),
    index: int(i),
    unit: ArabicMarkUnit
): void
fun arabic_mark_initialize{p,c:nat | 4 * c <= p}(permutation: !BufN(p), count: int(c)): void

(* counts: one word per mark role (4 roles), so every role is a proven slot. *)
viewtypedef ArabicRoleCounts = BufN(16)

(* The permutation holds one word per scalar (4*c <= p), so every position below
   the static scalar count c is a proven word offset. *)
fun arabic_mark_groups{p,c:nat | 4 * c <= p}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    counts: !ArabicRoleCounts,
    count: int(c)
): void
(* false when a permutation word leaves the group or a cycle does not close. *)
fun arabic_mark_permute{p,c:nat | 4 * c <= p}(
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    count: int(c)
): bool
fun arabic_mark_classify{p,c,s,f:nat | s <= f; f <= c; 4 * c <= p}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    counts: !ArabicRoleCounts,
    start: int(s),
    finish: int(f),
    count: int(c)
): void
