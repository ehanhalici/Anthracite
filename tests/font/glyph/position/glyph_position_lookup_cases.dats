#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"

fun check(words: string): Nat = let
    val b = position_context_single(words, TestBaseClasses())
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0006 0007", errors)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 3, 2, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1024, 0, 0, 0)
                + position_test_values(p, 1, 5, 0, 0, 0)
                + position_test_values(p, 2, 0, 0, 0, 0)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 3, 2, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1024, 0, 0, 0)
                + position_test_values(p, 1, 10, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

implement position_test_lookup_cases() =
    check(
        "0001 0000 0002 000A 0018 0001 0008 0004 0000 0001 0001 0005 0001 0008 0004 0005 0001 0002 0005 0006"
    )
        + check(
            "0009 0000 0002 000A 0012 0001 0001 0000 0010 0001 0001 0000 0016 0001 0008 0004 0000 0001 0001 0005 0001 0008 0004 0005 0001 0002 0005 0006"
        )
