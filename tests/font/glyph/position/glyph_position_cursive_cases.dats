#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"

datatype CursiveTestRoot =
      FirstRoot
    | LastRoot

(* The lookup flag word 0001 makes the last glyph of a chain its root. *)
fun fixture(root: CursiveTestRoot): Buf =
    case+ root of
    | FirstRoot() => position_context_single(
            "0003 0000 0001 0008 0001 000E 0002 0000 0016 001C 0000 0001 0002 0005 0006 0001 0064 00C8 0002 012C 0190 0007",
            TestBaseClasses()
        )
    | LastRoot() => position_context_single(
            "0003 0001 0001 0008 0001 000E 0002 0000 0016 001C 0000 0001 0002 0005 0006 0001 0064 00C8 0002 012C 0190 0007",
            TestBaseClasses()
        )

staload "foundation/arith.sats"

fun cursive(parent: GlyphLinkId, y: GlyphCoord): GlyphPosition =
    @{
        xAdvance = 0,
        yAdvance = 0,
        xOffset = 0,
        yOffset = y,
        attachment = AttachmentCursive(),
        parent = parent,
        anchorX = 0,
        anchorY = 0
    }

fun check(
    d: GlyphPositionDirection,
    root: CursiveTestRoot,
    xa: int,
    xc: int,
    xoa: int,
    xoc: int,
    ya: int,
    yc: int
): Nat = let
    val b = fixture(root)
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0006", errors)
    val () = position_test_set(
        p,
        1,
        @{
            xAdvance = 500,
            yAdvance = 0,
            xOffset = 0,
            yOffset = 0,
            attachment = AttachmentNone(),
            parent = ~1,
            anchorX = 0,
            anchorY = 0
        }
    )
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, d), 2, 1, errors)
    val p = position_test_frozen(glyph_position_finish(p, d), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, xa, 0, xoa, ya)
                + position_test_values(p, 1, xc, 0, xoc, yc)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

fun reverse(): Nat = let
    val b = fixture(LastRoot())
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    var errors: Nat = 0
    val p = position_test_run("0005 0006 0009 000A 000B", errors)
    val () = position_test_set(p, 0, cursive(3, 17))
    and () = position_test_set(p, 3, cursive(4, 23))
    val () = position_test_set(
        p,
        4,
        @{
            xAdvance = 0,
            yAdvance = 0,
            xOffset = 0,
            yOffset = 31,
            attachment = AttachmentNone(),
            parent = ~1,
            anchorX = 0,
            anchorY = 0
        }
    )
    val p = position_test_take(position_test_lookup(b, g, m, p, 0, PositionRTL()), 5, 1, errors)
    val p = position_test_frozen(glyph_position_finish(p, PositionRTL()), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, ~100, 0, ~100, 200)
                + position_test_values(p, 3, 0, 0, 0, 183)
                + position_test_values(p, 4, 0, 0, 0, 160)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = ot_position_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

implement position_test_cursive_cases() =
    check(PositionLTR(), FirstRoot(), 100, 200, 0, ~300, 0, ~200)
        + check(PositionLTR(), LastRoot(), 100, 200, 0, ~300, 200, 0)
        + check(PositionRTL(), FirstRoot(), 924, 300, ~100, 0, 0, ~200)
        + check(PositionRTL(), LastRoot(), 924, 300, ~100, 0, 200, 0)
        + reverse()
