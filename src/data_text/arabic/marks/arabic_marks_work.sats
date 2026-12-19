staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
staload "data_text/arabic/marks/arabic_marks.sats"

fun arabic_mark_step(
    state: ArabicMarkState,
    ccc: int,
    modifier: ArabicMarkModifier
):<1> ArabicMarkStep
fun arabic_mark_modifier_of(mcm: !PropertyMap(9), cp: int):<1> ArabicMarkModifier
fun arabic_mark_role_code(role: ArabicMarkRole):<1> [r:nat | r < 4] int(r)
fun arabic_mark_unit{n,i:nat | i < n}(source: !ScalarTextOf(n), index: int(i)):<1> ArabicMarkUnit
(* Stores the unit at index: the three scalar columns hold every index below the count. *)
fun arabic_mark_store{n,i:nat | i < n}(
    source: !ScalarTextOf(n),
    index: int(i),
    unit: ArabicMarkUnit
):<!wrt> void

(* The room the reordering of a group works in, allocated on the first group of two or more
   marks and grown only for a longer one: one buffer holding, for each of the m group positions,
   the three scalar words (positions 3 * i .. 3 * i + 2) and, after the 12 * m words, a role
   byte, so 13 * m <= n. m is also carried as a value (the capacity test of a longer group). *)
datavtype ArabicMarkScratchOf(m:int) =
    | ArabicMarkNoScratch(0) of ()
    | {n:nat | 13 * m <= n} ArabicMarkScratch(m) of (int(m), BufN(n))

(* A scratch that holds g positions: the one given when it already does, else a fresh one. *)
fn arabic_mark_reserve{m,g:nat | g <= ARABIC_MARKS_LIMIT}(
    scratch: ArabicMarkScratchOf(m),
    size: int(g)
):<1> [k:nat | g <= k] ArabicMarkScratchOf(k)
fun arabic_mark_scratch_free{m:nat}(scratch: ArabicMarkScratchOf(m)):<1> void

(* Reorders the group [start, start + size) of the source in place into the stable order
   below modifiers, above modifiers, shadda, the rest. The scratch holds the group. *)
fun arabic_mark_classify{c,m,s,g:nat | s + g <= c; g <= m; c <= ARABIC_MARKS_LIMIT}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    scratch: !ArabicMarkScratchOf(m),
    start: int(s),
    size: int(g)
):<1> void

(* Reorders every group of nonstarters (a run of non-zero ccc) of the source. *)
fun arabic_mark_groups{c:nat | c <= ARABIC_MARKS_LIMIT}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    count: int(c)
):<1> void
