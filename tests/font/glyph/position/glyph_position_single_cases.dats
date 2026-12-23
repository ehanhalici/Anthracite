#include "font/glyph/position/glyph_position_context_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun basic(): Nat = let
    val b = position_context_single(
        "0001 0000 0001 0008 0001 000A 0005 FFFF 0002 0001 0002 0005 0006",
        TestBaseClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0006 0007", errors)
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionLTR()), 3, 2, errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1026, 0, ~1, 0)
                + position_test_values(p, 1, 2, 0, ~1, 0)
                + position_test_values(p, 2, 0, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

fun atomic(): Nat = let
    val b = position_context_single(
        "0001 0000 0001 0008 0001 000A 0005 FFFF 0002 0001 0002 0005 0006",
        TestBaseClasses()
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0006", errors)
    val () = position_test_set(
        p,
        1,
        @{
            xAdvance = GLYPH_COORD_MAX_VALUE,
            yAdvance = 0,
            xOffset = 0,
            yOffset = 0,
            attachment = AttachmentNone(),
            parent = ~1,
            anchorX = 0,
            anchorY = 0
        }
    )
    val+ ~GlyphPositionResult(p, status, v, matches) =
        position_test_lookup(b, g, m, p, 0, PositionLTR())
    val ok =
        case+ status of
        | PositionOverflow() => true
        | PositionReady() => false
        | PositionDomain() => false
        | PositionReference() => false
        | PositionCapacity() => false
        | PositionVariation() => false
        | PositionDevice() => false
        | PositionContextSet() => false
        | PositionContextRule() => false
        | PositionContextAction() => false
    val () = errors := (errors + test_miss(ok andalso ieq(v, 0) andalso ieq(matches, 0)))
    val () =
        errors :=
            errors
                + position_test_values(p, 0, 1024, 0, 0, 0)
                + position_test_values(p, 1, GLYPH_COORD_MAX_VALUE, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

implement position_test_single_cases() = basic() + atomic()
