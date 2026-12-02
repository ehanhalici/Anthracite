staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
staload "data_text/arabic/marks/arabic_marks.sats"

fun arabic_mark_step(state: ArabicMarkState, ccc: int, modifier: ArabicMarkModifier): ArabicMarkStep
fun arabic_mark_modifier_of(mcm: !PropertyMap(9), cp: int): ArabicMarkModifier
fun arabic_mark_role_code(role: ArabicMarkRole): [r:nat | r < 4] int(r)
fun arabic_mark_unit{n,i:nat | i < n}(source: !ScalarTextOf(n), index: int(i)): ArabicMarkUnit
(* Stores the unit at index: the three scalar columns hold every index below the count. *)
fun arabic_mark_store{n,i:nat | i < n}(
    source: !ScalarTextOf(n),
    index: int(i),
    unit: ArabicMarkUnit
): void

(* The room the reordering of one group works in: a role byte and the three scalar words of every
   group position below m. Written and read at proven positions only. *)
datavtype ArabicMarkScratchOf(m:int) =
    | {r,a,b,e:nat | m <= r; 4 * m <= a; 4 * m <= b; 4 * m <= e} ArabicMarkScratch of (
          BufN(r),
          BufN(a),
          BufN(b),
          BufN(e)
      )

(* Reorders the group [start, start + size) of the source in place into the stable order
   below modifiers, above modifiers, shadda, the rest. The scratch holds the group. *)
fun arabic_mark_classify{c,m,s,g:nat | s + g <= c; g <= m; c <= ARABIC_MARKS_LIMIT}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    scratch: !ArabicMarkScratchOf(m),
    start: int(s),
    size: int(g)
): void

(* Reorders every group of nonstarters (a run of non-zero ccc) of the source. *)
fun arabic_mark_groups{c:nat | c <= ARABIC_MARKS_LIMIT}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    count: int(c)
): void
