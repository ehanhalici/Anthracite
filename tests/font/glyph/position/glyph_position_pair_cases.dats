#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"

(* The lookup flag word 0008 skips marks. *)
fun basic(): Nat = let
    val b = position_context_single(
        "0002 0008 0001 0008 0001 000C 0004 0000 0001 0012 0001 0001 0005 0001 0006 FFF6",
        TestBaseClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0007 0006", errors)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 3, 1, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1014, 0, 0, 0)
                + position_test_values(p, 1, 0, 0, 0, 0)
                + position_test_values(p, 2, 0, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

fun blocked(): Nat = let
    val b = position_context_single(
        "0002 0000 0001 0008 0001 000C 0004 0000 0001 0012 0001 0001 0005 0001 0006 FFF6",
        TestBaseClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0006 0006", errors)
    val () = position_test_mask(p, 1, 2u)
    val p = position_test_take(
        position_test_masked_lookup(b, g, m, p, 0, 1u, PositionLTR()),
        3,
        0,
        errors
    )
    val () = errors := errors + position_test_values(p, 0, 1024, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

implement position_test_pair_cases() = basic() + blocked()
