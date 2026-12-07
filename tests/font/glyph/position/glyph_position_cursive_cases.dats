#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_cursive.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
#include "font/opentype/position/gpos_test_cursive.hats"

fun gpos_cursive_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestCursiveRead =
    test_cursive_parse(b, span, glyphs)

fun glyph_position_cursive_t_at{nb:nat}{m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposCursiveOf(m),
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_position_cursive(b, table, inner_, positioned, flags, set, selection, direction)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_cursive(b, table, h_, positioned, flags, set, selection, direction)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_cursive_t_bound{nb:nat}(
    b: !BufN(nb),
    table: !TestCursive,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val+ TestCursive(m, inner) = table
in
    (* The table was bound to the first m bytes of its image: the one comparison of the query. *)
    if m <= bufn_capacity(b) then
        glyph_position_cursive_t_at(
            b,
            inner,
            metadata,
            positioned,
            flags,
            set,
            selection,
            direction
        )
    else
        GlyphPositionResult(positioned, PositionReference(), 0, 0)
end

fun glyph_position_cursive_t(
    b: !Buf,
    table: !TestCursive,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r = glyph_position_cursive_t_bound(
        b,
        table,
        metadata,
        positioned,
        flags,
        set,
        selection,
        direction
    )
    val () = buf_unindex_borrow(b)
in
    r
end

datatype CursiveTestRoot =
      FirstRoot
    | LastRoot

fun cursive_position_test_failed(): TestCursive = anth_die_box()

fun table(b: !Buf): TestCursive =
    case+ gpos_cursive_parse_t(b, position_test_span(b), 128) of
    | ~TestCursiveRejected(e) => cursive_position_test_failed()
    | ~TestCursiveAccepted(t) => t

fun flags(root: CursiveTestRoot): OtLookupFlags =
    @{
        rtl =
            case+ root of
            | FirstRoot() => false
            | LastRoot() => true,
        ignoreBase = false,
        ignoreLigature = false,
        ignoreMarks = false,
        useMarkSet = false,
        attachment = 0
    }

fun cursive(parent: GlyphLinkId, y: int): GlyphPosition =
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
    val b = position_test_fixture(
        "0001 000E 0002 0000 0016 001C 0000 0001 0002 0005 0006 0001 0064 00C8 0002 012C 0190 0007",
        TestBaseClasses()
    )
    val t = table(b)
    and m = position_test_metadata(b)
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
    val p = position_test_take(
        glyph_position_cursive_t(b, t, m, p, flags(root), 0, position_test_all(), d),
        2,
        1,
        errors
    )
    val p = position_test_frozen(glyph_position_finish(p, d), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, xa, 0, xoa, ya)
                + position_test_values(p, 1, xc, 0, xoc, yc)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_cursive_dispose(t)
    and () = buf_free(b)
in
    errors
end

fun reverse(): Nat = let
    val b = position_test_fixture(
        "0001 000E 0002 0000 0016 001C 0000 0001 0002 0005 0006 0001 0064 00C8 0002 012C 0190 0007",
        TestBaseClasses()
    )
    val t = table(b)
    and m = position_test_metadata(b)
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
    val p = position_test_take(
        glyph_position_cursive_t(
            b,
            t,
            m,
            p,
            flags(LastRoot()),
            0,
            position_test_all(),
            PositionRTL()
        ),
        5,
        1,
        errors
    )
    val p = position_test_frozen(glyph_position_finish(p, PositionRTL()), errors)
    val () =
        errors :=
            errors
                + position_test_values(p, 0, ~100, 0, ~100, 200)
                + position_test_values(p, 3, 0, 0, 0, 183)
                + position_test_values(p, 4, 0, 0, 0, 160)
    val () = glyph_position_dispose(p)
    and () = glyph_metadata_dispose(m)
    and () = test_cursive_dispose(t)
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
