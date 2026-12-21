#include "data_text/arabic/marks/arabic_marks_internal.hats"

vtypedef Slots(l:addr,g:int) = arrayptr(ArabicMarkSlot, l, g)

fn slot_get{l:addr}{r,i:nat | i < r}(room: !Slots(l, r), i: int(i)):<> ArabicMarkSlot =
    arrayptr_get_at<ArabicMarkSlot>(room, g1int2uint_int_size(i))

fn slot_put_unit{l:addr}{r,i:nat | i < r}(
    room: !Slots(l, r),
    i: int(i),
    unit: ArabicMarkUnit
):<!wrt> void = let
    val slot = slot_get(room, i)
in
    arrayptr_set_at<ArabicMarkSlot>(room, g1int2uint_int_size(i), @{unit = unit, role = slot.role})
end

fn slot_put_role{l:addr}{r,i:nat | i < r}(
    room: !Slots(l, r),
    i: int(i),
    role: ArabicMarkRoleByte
):<!wrt> void = let
    val slot = slot_get(room, i)
in
    arrayptr_set_at<ArabicMarkSlot>(room, g1int2uint_int_size(i), @{unit = slot.unit, role = role})
end

(* One role of a group, by its code: the units of the group whose role byte equals want are copied
   to the scratch from position w on, in order. w + n <= g where n counts the units left to place,
   so a copy at w < g is a proven word offset. The scan ends early when the n units are placed. *)
fun emit
    {g,s,k,w,n,r,c:nat | k <= g; w + n <= g; g <= r; s + g <= c; c <= ARABIC_MARKS_LIMIT}
    {lr:addr}
    .<g-k>.
(
    size: int(g),
    source: !ScalarTextOf(c),
    room: !Slots(lr, r),
    want: ArabicMarkRoleByte,
    start: int(s),
    index: int(k),
    place: int(w),
    left: int(n)
):<1> void =
    if left = 0 then
        ()
    else if index >= size then
        ()
    else if (slot_get(room, index)).role = want then let
        val unit = arabic_mark_unit(source, start + index)
        val () = slot_put_unit(room, place, unit)
    in
        emit(size, source, room, want, start, index + 1, place + 1, left - 1)
    end else
        emit(size, source, room, want, start, index + 1, place, left)

(* Writes the scratch positions [j, g) back over the group, in scratch order. *)
fun copy_back
    {g,s,j,r,c:nat | j <= g; g <= r; s + g <= c; c <= ARABIC_MARKS_LIMIT}
    {lr:addr}
    .<g-j>.
(
    size: int(g),
    source: !ScalarTextOf(c),
    room: !Slots(lr, r),
    start: int(s),
    index: int(j)
):<!wrt> void =
    if index >= size then
        ()
    else let
        val slot = slot_get(room, index)
        val () = arabic_mark_store(source, start + index, slot.unit)
    in
        copy_back(size, source, room, start, index + 1)
    end

(* Places the four roles one after the other: the role counts a, b, c, d add up to the group size,
   so every role begins where the previous one ends and ends within the group. Every scan selects
   exactly the bytes the counting pass wrote, so each role fills its own count. *)
fn place
    {g,s,a,b,c,d,r,e:nat | a + b + c + d == g; g <= r; s + g <= e; e <= ARABIC_MARKS_LIMIT}
    {lr:addr}
(
    size: int(g),
    source: !ScalarTextOf(e),
    room: !Slots(lr, r),
    start: int(s),
    below: int(a),
    above: int(b),
    shadda: int(c),
    other: int(d)
):<1> void = let
    val () =
        emit(size, source, room, arabic_mark_role_code(MarkModifierBelow()), start, 0, 0, below)
    val () =
        emit(size, source, room, arabic_mark_role_code(MarkModifierAbove()), start, 0, below, above)
    val () = emit(
        size,
        source,
        room,
        arabic_mark_role_code(MarkShadda()),
        start,
        0,
        below + above,
        shadda
    )
    val () = emit(
        size,
        source,
        room,
        arabic_mark_role_code(MarkOther()),
        start,
        0,
        below + above + shadda,
        other
    )
in
    copy_back(size, source, room, start, 0)
end

(* Roles are a function of the scalar run: the counting pass computes each role once and keeps its
   code as a byte of the scratch, so the placing passes read bytes and recompute nothing. The four
   counts a + b + c + d equal the number k of positions visited. *)
fun count_roles
    {g,s,k,n,a,b,c,d,r,e:nat |
        k + n == g;
        a + b + c + d == k;
        g <= r;
        s + g <= e;
        e <= ARABIC_MARKS_LIMIT
    }
    {lr:addr}
    .<n>.
(
    left: int(n),
    size: int(g),
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(e),
    room: !Slots(lr, r),
    start: int(s),
    index: int(k),
    state: ArabicMarkState,
    below: int(a),
    above: int(b),
    shadda: int(c),
    other: int(d)
):<1> void =
    if left = 0 then
        place(size, source, room, start, below, above, shadda, other)
    else let
        val cp = scalar_value_at(source, start + index)
        val info = normalization_info_of(data, cp)
        val step = arabic_mark_step(state, info.ccc, arabic_mark_modifier_of(mcm, cp))
        val () = slot_put_role(room, index, arabic_mark_role_code(step.role))
    in
        case+ step.role of
        | MarkModifierBelow() => count_roles(
                left - 1,
                size,
                data,
                mcm,
                source,
                room,
                start,
                index + 1,
                step.state,
                below + 1,
                above,
                shadda,
                other
            )
        | MarkModifierAbove() => count_roles(
                left - 1,
                size,
                data,
                mcm,
                source,
                room,
                start,
                index + 1,
                step.state,
                below,
                above + 1,
                shadda,
                other
            )
        | MarkShadda() => count_roles(
                left - 1,
                size,
                data,
                mcm,
                source,
                room,
                start,
                index + 1,
                step.state,
                below,
                above,
                shadda + 1,
                other
            )
        | MarkOther() => count_roles(
                left - 1,
                size,
                data,
                mcm,
                source,
                room,
                start,
                index + 1,
                step.state,
                below,
                above,
                shadda,
                other + 1
            )
    end

(* A group of one mark is already in order; an empty scratch holds only an empty group. *)
implement arabic_mark_classify{c,m,s,g}(data, mcm, source, scratch, start, size) =
    case+ scratch of
    | ArabicMarkNoScratch() => ()
    | ArabicMarkScratch(capacity, room) =>
        if size <= 1 then
            ()
        else
            count_roles(
                size,
                size,
                data,
                mcm,
                source,
                room,
                start,
                0,
                @{ccc = 0, gate = MarkPrefixOpen()},
                0,
                0,
                0,
                0
            )
