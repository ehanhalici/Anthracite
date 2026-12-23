#include "text/arabic/marks/arabic_marks_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "./../../../support/test_scalar_text.hats"

fun fill{a,b,c,n,i:nat | 4 * n + 4 * i <= a; 4 * n + 4 * i <= b; 4 * n + 4 * i <= c} .<n>. (
    left: int(n),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    index: int(i),
    total: int
): void =
    if left = 0 then
        ()
    else let
        val cp = (
            if ieq(index, 0) then
                1576
            else if ieq(index, 1) then
                1614
            else if ieq(index, total - 1) then
                1617
            else
                1620
        ): Nat
        val () = bufn_set32(values, index, cp)
        and () = bufn_set32(starts, index, index * 4)
        and () = bufn_set32(ends, index, (index + 1) * 4)
    in
        fill(left - 1, values, starts, ends, index + 1, total)
    end

fun source(): ScalarText = let
    val count = 32771
    val values = bufn_make(4 * 32771)
    val starts = bufn_make(4 * 32771)
    and ends = bufn_make(4 * 32771)
    val () = fill(32771, values, starts, ends, 0, count)
in
    scalar_text_of(values, starts, ends, count, 0)
end

fun check{n:nat} .<n>. (left: int(n), text: !ScalarText, index: int, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val cp =
            if ieq(index, 0) then
                1576
            else if ieq(index, 32769) then
                1617
            else if ieq(index, 32770) then
                1614
            else
                1620
        val original =
            if ieq(index, 0) then
                0
            else if ieq(index, 32769) then
                32770
            else if ieq(index, 32770) then
                1
            else
                (index + 1)
        val ok =
            scalar_value_is(text, index, cp)
                andalso scalar_start_is(text, index, g0int_mul(original, 4))
    in
        check(left - 1, text, (index + 1), (acc + test_miss(ok)))
    end

implement marks_test_stress(data, mcm) = let
    val before = mem_live()
    val text = source()
    val errors = (
        case+ arabic_marks_apply(data, mcm, text) of
        | ~ArabicMarksRejected(e) => 1
        | ~ArabicMarksReady(result) => let
                val errors: Nat = check(32771, result, 0, 0)
                val () = scalar_dispose(result)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
in
    (errors + (test_miss(ieq(before, mem_live()))))
end
