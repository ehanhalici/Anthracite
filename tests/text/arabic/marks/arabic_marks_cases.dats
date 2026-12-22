#include "text/arabic/marks/arabic_marks_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "./../../../support/test_scalar_text.hats"

fun rows{c,n,i:nat} .<n>. (
    left: int(n),
    source: !ScalarText,
    want: !BufN(c),
    index: int(i),
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else if 8 * index + 8 <= bufn_capacity(want) then let
        val original = bufn_get32(want, 2 * index + 1)
        val ok =
            scalar_value_is(source, index, bufn_get32(want, 2 * index))
                andalso scalar_start_is(source, index, original * 4)
                andalso scalar_end_is(source, index, (original + 1) * 4)
    in
        rows(left - 1, source, want, index + 1, (acc + test_miss(ok)))
    end else
        (acc + 1)

implement marks_test_case(data, mcm, words, want) = let
    val source = marks_test_source(words)
    val expected = marks_test_words(want)
    val count = (buf_len(expected) / 8)
    val [w:int] wanted = buf_index_open(expected)
    val errors = (
        case+ arabic_marks_apply(data, mcm, source) of
        | ~ArabicMarksRejected(e) => 1
        | ~ArabicMarksReady(result) => let
                val errors = (
                    if ieq(count, scalar_count(result)) then (let
                        val n = airlock_int(count)
                    in
                        if n >= 0 then
                            rows(n, result, wanted, 0, 0)
                        else
                            1
                    end) else
                        1
                ): Nat
                val () = scalar_dispose(result)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(source)
    and () = bufn_free(wanted)
in
    errors
end

implement marks_test_cases(data, mcm) =
    marks_test_case(data, mcm, "0628 064E 0651", "0628 0 0651 2 064E 1")
        + marks_test_case(data, mcm, "0628 0651 064E", "0628 0 0651 1 064E 2")
        + marks_test_case(data, mcm, "0628 064E 034F 0651", "0628 0 064E 1 034F 2 0651 3")
        + marks_test_case(
            data,
            mcm,
            "0628 0650 0655 06E3 0651 0654",
            "0628 0 0655 2 06E3 3 0654 5 0651 4 0650 1"
        )
        + marks_test_case(
            data,
            mcm,
            "0628 0651 064E 0653 0654",
            "0628 0 0651 1 064E 2 0653 3 0654 4"
        )
        + marks_test_case(data, mcm, "0623 064E", "0627 0 0654 0 064E 1")
        + marks_test_case(
            data,
            mcm,
            "0628 064E 0651 10EF4 10EF6 10EF9",
            "0628 0 10EF4 3 10EF6 4 10EF9 5 0651 2 064E 1"
        )
        + marks_test_case(data, mcm, "0651 064E", "0651 0 064E 1")
        + marks_test_case(data, mcm, "0628 0651 0651 064E", "0628 0 0651 1 0651 2 064E 3")
        + marks_test_case(
            data,
            mcm,
            "0041 0020 0628 064E 0651 0020 0628 0651 064E",
            "0041 0 0020 1 0628 2 0651 4 064E 3 0020 5 0628 6 0651 7 064E 8"
        )
        + marks_test_case(data, mcm, "", "")
