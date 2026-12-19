#include "data_text/arabic/marks/arabic_marks_internal.hats"

(* The scratch layout of a group of g positions (13 * g <= n): position i holds its scalar, start
   and finish words at word offsets 3 * i, 3 * i + 1 and 3 * i + 2, and its role byte follows the
   12 * g bytes of words, at byte 12 * g + i. *)

(* One role of a group, by its code: the units of the group whose role byte equals want are copied
   to the scratch from position w on, in order. w + n <= g where n counts the units left to place,
   so a copy at w < g is a proven word offset. The scan ends early when the n units are placed. *)
fun emit
    {g,s,k,w,n,r,c:nat | k <= g; w + n <= g; 13 * g <= r; s + g <= c; c <= ARABIC_MARKS_LIMIT}
    .<g-k>.
(
    size: int(g),
    source: !ScalarTextOf(c),
    room: !BufN(r),
    want: int,
    start: int(s),
    index: int(k),
    place: int(w),
    left: int(n)
):<1> void =
    if left = 0 then
        ()
    else if index >= size then
        ()
    else if ieq(bufn_get(room, 12 * size + index), want) then let
        val unit = arabic_mark_unit(source, start + index)
        val () = bufn_set32(room, 3 * place, unit.scalar)
        val () = bufn_set32(room, 3 * place + 1, unit.start)
        val () = bufn_set32(room, 3 * place + 2, unit.finish)
    in
        emit(size, source, room, want, start, index + 1, place + 1, left - 1)
    end else
        emit(size, source, room, want, start, index + 1, place, left)

(* Writes the scratch positions [j, g) back over the group, in scratch order. *)
fun copy_back{g,s,j,r,c:nat | j <= g; 13 * g <= r; s + g <= c; c <= ARABIC_MARKS_LIMIT} .<g-j>. (
    size: int(g),
    source: !ScalarTextOf(c),
    room: !BufN(r),
    start: int(s),
    index: int(j)
):<!wrt> void =
    if index >= size then
        ()
    else let
        val () = scalar_put_at(
            source,
            start + index,
            bufn_get32(room, 3 * index),
            bufn_get32(room, 3 * index + 1),
            bufn_get32(room, 3 * index + 2)
        )
    in
        copy_back(size, source, room, start, index + 1)
    end

(* Places the four roles one after the other: the role counts a, b, c, d add up to the group size,
   so every role begins where the previous one ends and ends within the group. Every scan selects
   exactly the bytes the counting pass wrote, so each role fills its own count. *)
fn place
    {g,s,a,b,c,d,r,e:nat | a + b + c + d == g; 13 * g <= r; s + g <= e; e <= ARABIC_MARKS_LIMIT}
(
    size: int(g),
    source: !ScalarTextOf(e),
    room: !BufN(r),
    start: int(s),
    below: int(a),
    above: int(b),
    shadda: int(c),
    other: int(d)
):<1> void = let
    val () = emit(size, source, room, 0, start, 0, 0, below)
    val () = emit(size, source, room, 1, start, 0, below, above)
    val () = emit(size, source, room, 2, start, 0, below + above, shadda)
    val () = emit(size, source, room, 3, start, 0, below + above + shadda, other)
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
        13 * g <= r;
        s + g <= e;
        e <= ARABIC_MARKS_LIMIT
    }
    .<n>.
(
    left: int(n),
    size: int(g),
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(e),
    room: !BufN(r),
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
        val () = bufn_set(room, 12 * size + index, arabic_mark_role_code(step.role))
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
