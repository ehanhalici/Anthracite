staload "mem.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
staload "data_text/arabic/marks/arabic_marks.sats"

fun arabic_mark_step(
    state: ArabicMarkState,
    ccc: NormCcc,
    modifier: ArabicMarkModifier
):<1> ArabicMarkStep
fun arabic_mark_modifier_of(mcm: !PropertyMap(9), cp: UnicodeScalar):<1> ArabicMarkModifier

(* The code of a role as the scratch stores it: one byte below 4. *)
typedef ArabicMarkRoleByte = [r:nat | r < 4] char(r)

fun arabic_mark_role_code(role: ArabicMarkRole):<> ArabicMarkRoleByte
fun arabic_mark_unit{n,i:nat | i < n}(source: !ScalarTextOf(n), index: int(i)):<1> ArabicMarkUnit
(* Stores the unit at index: the three scalar columns hold every index below the count. *)
fun arabic_mark_store{n,i:nat | i < n}(
    source: !ScalarTextOf(n),
    index: int(i),
    unit: ArabicMarkUnit
):<!wrt> void

(* The room the reordering of a group works in, allocated on the first group of two or more
   marks and grown only for a longer one: one typed column of m slots. unit is the i-th mark of the
   sorted order, role the role byte of the group's i-th mark (the two are written in different
   passes and only share the slot). *)
typedef ArabicMarkSlot = @{
    unit = ArabicMarkUnit,
    role = ArabicMarkRoleByte
}

datavtype ArabicMarkScratchOf(m:int) =
    | ArabicMarkNoScratch(0) of ()
    | {l:addr} ArabicMarkScratch(m) of (int(m), arrayptr(ArabicMarkSlot, l, m))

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
