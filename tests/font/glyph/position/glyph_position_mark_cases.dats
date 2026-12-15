#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"

fun base(d: GlyphPositionDirection, want: int): Nat = let
    val b = position_context_single(
        "0004 0000 0001 0008 0001 000C 0014 0002 001C 0032 0001 0002 0007 0008 0001 0002 0005 0006 0002 0000 000A 0001 0010 0001 000A 0014 0001 001E 0028 0002 000A 0010 0000 0016 0001 0064 00C8 0001 012C 0190 0001 01F4 0258",
        TestBaseClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0007 0008", errors)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, d), 3, 2, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 1, 0, 0, 90, 180)
                + position_test_values(p, 2, 0, 0, 270, 360)
    val p = position_test_frozen(glyph_position_finish(p, d), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 1, 0, 0, want, 180)
                + position_test_values(p, 2, 0, 0, want + 180, 360)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

fun mark(): Nat = let
    val b = position_context_single(
        "0006 0000 0001 0008 0001 000C 0014 0002 001C 0032 0001 0002 0007 0008 0001 0002 0005 0007 0002 0000 000A 0001 0010 0001 000A 0014 0001 001E 0028 0002 000A 0010 0000 0016 0001 0064 00C8 0001 012C 0190 0001 01F4 0258",
        TestMarkClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0007 0008", errors)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 3, 2, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 1, 0, 0, 90, 180)
                + position_test_values(p, 2, 0, 0, 470, 740)
    val p = position_test_frozen(glyph_position_finish(p, PositionLTR()), errors)
    val () = errors := errors + position_test_values(p, 2, 0, 0, ~464, 740)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

fun ligature(): Nat = let
    val b = position_context_single(
        "0005 0000 0001 0008 0001 000C 0014 0002 001C 0032 0001 0002 0007 0008 0001 0002 0005 0006 0002 0000 000A 0001 0010 0001 000A 0014 0001 001E 0028 0002 0006 0022 0002 000A 0010 0000 0016 0001 0064 00C8 0001 012C 0190 0001 01F4 0258 0001 0006 0000 0001 02BC 0320",
        TestBaseClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0008", errors)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 2, 1, errors)
    val () = errors := errors + position_test_values(p, 1, 0, 0, 470, 560)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

implement position_test_mark_cases() =
    base(PositionLTR(), ~934) + base(PositionRTL(), 90) + mark() + ligature()
