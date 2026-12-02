#include "data_text/arabic/marks/arabic_marks_internal.hats"

(* One role of a group, by its code: the units of the group whose role byte equals want are copied
   to the scratch from position w on, in order. w + n <= g where n counts the units left to place,
   so a copy at w < g is a proven word offset. The scan ends early when the n units are placed. *)
fun emit
    {g,s,k,w,n,r,a,b,e,c:nat |
        k <= g;
        w + n <= g;
        g <= r;
        4 * g <= a;
        4 * g <= b;
        4 * g <= e;
        s + g <= c;
        c <= ARABIC_MARKS_LIMIT
    }
    .<g-k>.
(
    size: int(g),
    source: !ScalarTextOf(c),
    roles: !BufN(r),
    scalars: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(e),
    want: int,
    start: int(s),
    index: int(k),
    place: int(w),
    left: int(n)
): void =
    if left = 0 then
        ()
    else if index >= size then
        ()
    else if ieq(bufn_get(roles, index), want) then let
        val unit = arabic_mark_unit(source, start + index)
        val () = bufn_set32(scalars, place, unit.scalar)
        val () = bufn_set32(starts, place, unit.start)
        val () = bufn_set32(ends, place, unit.finish)
    in
        emit(
            size,
            source,
            roles,
            scalars,
            starts,
            ends,
            want,
            start,
            index + 1,
            place + 1,
            left - 1
        )
    end else
        emit(size, source, roles, scalars, starts, ends, want, start, index + 1, place, left)

(* Writes the scratch positions [j, g) back over the group, in scratch order. *)
fun copy_back
    {g,s,j,a,b,e,c:nat |
        j <= g;
        4 * g <= a;
        4 * g <= b;
        4 * g <= e;
        s + g <= c;
        c <= ARABIC_MARKS_LIMIT
    }
    .<g-j>.
(
    size: int(g),
    source: !ScalarTextOf(c),
    scalars: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(e),
    start: int(s),
    index: int(j)
): void =
    if index >= size then
        ()
    else let
        val () = scalar_put_at(
            source,
            start + index,
            bufn_get32(scalars, index),
            bufn_get32(starts, index),
            bufn_get32(ends, index)
        )
    in
        copy_back(size, source, scalars, starts, ends, start, index + 1)
    end

(* Places the four roles one after the other: the role counts a, b, c, d add up to the group size,
   so every role begins where the previous one ends and ends within the group. Every scan selects
   exactly the bytes the counting pass wrote, so each role fills its own count. *)
fun place
    {g,s,a,b,c,d,r,x,y,z,e:nat |
        a + b + c + d == g;
        g <= r;
        4 * g <= x;
        4 * g <= y;
        4 * g <= z;
        s + g <= e;
        e <= ARABIC_MARKS_LIMIT
    }
(
    size: int(g),
    source: !ScalarTextOf(e),
    roles: !BufN(r),
    scalars: !BufN(x),
    starts: !BufN(y),
    ends: !BufN(z),
    start: int(s),
    below: int(a),
    above: int(b),
    shadda: int(c),
    other: int(d)
): void = let
    val () = emit(size, source, roles, scalars, starts, ends, 0, start, 0, 0, below)
    val () = emit(size, source, roles, scalars, starts, ends, 1, start, 0, below, above)
    val () = emit(size, source, roles, scalars, starts, ends, 2, start, 0, below + above, shadda)
    val () =
        emit(size, source, roles, scalars, starts, ends, 3, start, 0, below + above + shadda, other)
in
    copy_back(size, source, scalars, starts, ends, start, 0)
end

(* Roles are a function of the scalar run: the counting pass computes each role once and keeps its
   code as a byte of the scratch, so the placing passes read bytes and recompute nothing. The four
   counts a + b + c + d equal the number k of positions visited. *)
fun count_roles
    {g,s,k,n,a,b,c,d,r,x,y,z,e:nat |
        k + n == g;
        a + b + c + d == k;
        g <= r;
        4 * g <= x;
        4 * g <= y;
        4 * g <= z;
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
    roles: !BufN(r),
    scalars: !BufN(x),
    starts: !BufN(y),
    ends: !BufN(z),
    start: int(s),
    index: int(k),
    state: ArabicMarkState,
    below: int(a),
    above: int(b),
    shadda: int(c),
    other: int(d)
): void =
    if left = 0 then
        place(size, source, roles, scalars, starts, ends, start, below, above, shadda, other)
    else let
        val cp = scalar_value_at(source, start + index)
        val info = normalization_info(data, cp)
        val step = arabic_mark_step(state, info.ccc, arabic_mark_modifier_of(mcm, cp))
        val () = bufn_set(roles, index, arabic_mark_role_code(step.role))
    in
        case+ step.role of
        | MarkModifierBelow() => count_roles(
                left - 1,
                size,
                data,
                mcm,
                source,
                roles,
                scalars,
                starts,
                ends,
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
                roles,
                scalars,
                starts,
                ends,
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
                roles,
                scalars,
                starts,
                ends,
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
                roles,
                scalars,
                starts,
                ends,
                start,
                index + 1,
                step.state,
                below,
                above,
                shadda,
                other + 1
            )
    end

(* A group of one mark is already in order. *)
implement arabic_mark_classify{c,m,s,g}(data, mcm, source, scratch, start, size) = let
    val+ ArabicMarkScratch(roles, scalars, starts, ends) = scratch
in
    if size <= 1 then
        ()
    else
        count_roles(
            size,
            size,
            data,
            mcm,
            source,
            roles,
            scalars,
            starts,
            ends,
            start,
            0,
            @{ccc = 0, gate = MarkPrefixOpen()},
            0,
            0,
            0,
            0
        )
end
