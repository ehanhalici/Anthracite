#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"

fun check(words: string, matches: int, second: int): Nat = let
    val b = position_context_single(words, TestBaseClasses())
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0005 0005", errors)
    val p =
        position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 3, matches, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1031, 0, 0, 0)
                + position_test_values(p, 1, second, 0, 0, 0)
                + position_test_values(p, 2, 0, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

implement position_test_lookup_pair_cases() =
    check(
        "0002 0000 0001 0008 0001 000C 0004 0001 0001 0012 0001 0001 0005 0001 0005 0007 0000",
        1,
        0
    )
        + check(
            "0002 0000 0001 0008 0001 000C 0004 0000 0001 0012 0001 0001 0005 0001 0005 0007",
            2,
            7
        )
