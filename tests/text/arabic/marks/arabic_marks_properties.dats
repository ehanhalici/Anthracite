#include "text/arabic/marks/arabic_marks_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun expected{c,n,i:nat} .<n>. (left: int(n), values: !BufN(c), cp: int, index: int(i)): int =
    if left = 0 then
        0
    else if 4 * index + 4 <= bufn_capacity(values) then (
        if ieq(cp, bufn_get32(values, index)) then
            1
        else
            expected(left - 1, values, cp, index + 1)
    ) else
        0

fun check{c,n:nat} .<n>. (
    left: int(n),
    mcm: !PropertyMap(9),
    values: !BufN(c),
    cp: Nat,
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val matches = ieq(property_value(mcm, cp), expected(17, values, cp, 0))
    in
        check(left - 1, mcm, values, (cp + 1), (errors + test_miss(matches)))
    end

implement marks_test_properties(mcm) = let
    val values = buf_index_open(marks_test_words(
        "0654 0655 0658 06DC 06E3 06E7 06E8 08CA 08CB 08CD 08CE 08CF 08D3 08F3 10EF4 10EF6 10EF9"
    ))
    val errors: Nat = check(1114112, mcm, values, 0, 0)
    val () = bufn_free(values)
in
    errors
end
