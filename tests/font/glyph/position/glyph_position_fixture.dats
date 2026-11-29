#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/opentype/tables/opentype_fixture.sats"

fun glyph_metadata_parse_t(b: !Buf, gdef: OtChild, font: int, glyphs: int): GlyphMetadataRead = let
    val () = buf_index_borrow(b)
    val r = glyph_metadata_parse(b, gdef, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun position_fixture_failed(): GlyphPositioned(0) = anth_die_box()

fun position_fixture_metadata_failed(): GlyphMetadata = anth_die_box()

fun position_fixture_freeze_failed(): GlyphPositioned(1) = anth_die_box()

fun class_words(c: PositionTestClasses): string =
    case+ c of
    | TestBaseClasses() => "0001 0000 000C 0000 0000 0000 0001 0005 0004 0001 0001 0003 0003"
    | TestMarkClasses() => "0001 0000 000C 0000 0000 0000 0001 0005 0004 0003 0003 0003 0003"

fun put_length{n:nat}(b: !BufN(n), value: int): void =
    if bufn_capacity(b) >= 4 then
        bufn_set32(b, 0, value)
    else
        ()

implement position_test_fixture(words, classes) = let
    var b = ot_fixture_words(words)
    val length = isub(buf_len(b), 8)
    and g = ot_fixture_words(class_words(classes))
    val () = buf_index_var(b)
    val () = put_length(b, length)
    val () = buf_unindex_var(b)
    val () = buf_append_at(b, g, 8, isub(buf_len(g), 8))
    val () = buf_free(g)
in
    b
end

(* The fixture length word 0 (native little-endian 32-bit, written by put_length), read with the
   total byte peek (the fixture is always longer than 4 bytes). *)
fun length_word(b: !Buf): int =
    iadd(
        iadd(buf_peek(b, 0), imul(buf_peek(b, 1), 256)),
        iadd(imul(buf_peek(b, 2), 65536), imul(buf_peek(b, 3), 16777216))
    )

implement position_test_span(b) = @{offset = 8, length = length_word(b)}

implement position_test_metadata(b) = let
    val start = iadd(8, length_word(b))
in
    case+ glyph_metadata_parse_t(
        b,
        @{kind = ChildPresent(), span = @{offset = start, length = isub(buf_len(b), start)}},
        3,
        128
    ) of
    | ~GlyphMetadataRejected(e) => position_fixture_metadata_failed()
    | ~GlyphMetadataAccepted(m) => m
end

fun append{n:nat} .<n>. (
    left: int(n),
    r: GlyphRun(0),
    b: !Buf,
    i: int,
    errors: &Nat >> _
): GlyphRun(0) =
    if left = 0 then
        r
    else let
        val seed: GlyphSeed = @{
            glyph = ot_fixture_read16(b, imul(i, 2)),
            scalar = 1576,
            sourceStart = imul(i, 2),
            sourceEnd = imul(iadd(i, 1), 2),
            cluster = i,
            mask = 3u
        }
        val r = run_test_take(glyph_run_append(r, seed), run_test_updated, errors)
    in
        append(left - 1, r, b, iadd(i, 1), errors)
    end

fun set_at{n:nat}(s: !GlyphStorage(n), at: GlyphNode(n), value: GlyphPosition): void =
    glyph_storage_set_position(s, at, value)

fun mask_at{n:nat}(s: !GlyphStorage(n), at: GlyphNode(n), mask: uint): void = let
    var c: GlyphCore = glyph_storage_core(s, at)
in
    glyph_storage_set_core(s, at, glyph_run_new_mask(c, mask))
end

(* A node outside the run is a broken fixture: fail loudly. *)
implement position_test_set(p, node, value) = let
    val+ PositionAccumulating(run, scale) = p
    val+ GlyphRun(phase, meta, s) = run
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => anth_die_void()
    | @{found = true, at = at} => set_at(s, at, value)
end

implement position_test_mask(p, node, mask) = let
    val+ PositionAccumulating(run, scale) = p
    val+ GlyphRun(phase, meta, s) = run
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => anth_die_void()
    | @{found = true, at = at} => mask_at(s, at, mask)
end

fun create(b: !Buf, size: int, errors: &Nat >> _): GlyphPositioned(0) = let
    val n = airlock_int(size)
in
    if n < 0 then let
        val () = println!("event=position_fixture status=rejected reason=negative_size")
    in
        position_fixture_failed()
    end else
        case+ glyph_run_make(3, 128, imul(size, 2), size) of
        | ~GlyphRunRejected(status) => position_fixture_failed()
        | ~GlyphRunCreated(run) => PositionAccumulating(
                glyph_run_position(glyph_run_substitute(append(n, run, b, 0, errors))),
                @{units = 1024, xPpem = 16, yPpem = 16}
            )
end

implement position_test_run(words, errors) = let
    val b = ot_fixture_words(words)
    val size = idiv(isub(buf_len(b), 8), 2)
    val p = create(b, size, errors)
    val () =
        if igt(size, 0) then
            position_test_set(
                p,
                0,
                @{
                    xAdvance = 1024,
                    yAdvance = 0,
                    xOffset = 0,
                    yOffset = 0,
                    attachment = AttachmentNone(),
                    parent = ~1,
                    anchorX = 0,
                    anchorY = 0
                }
            )
        else
            ()
    val () = buf_free(b)
in
    p
end

implement position_test_take(result, visited, matches, errors) = let
    val+ ~GlyphPositionResult(p, status, v, m) = result
    val () =
        if glyph_position_ready(status) andalso ieq(v, visited) andalso ieq(m, matches) then
            ()
        else
            errors := (errors + (1))
in
    p
end

implement position_test_frozen(result, errors) =
    case+ result of
    | ~PositionFinished(p) => p
    | ~PositionUnfinished(p, status) => let
            val () = glyph_position_dispose(p)
            val () = errors := (errors + (1))
        in
            position_fixture_freeze_failed()
        end

implement position_test_values(p, node, xa, ya, xo, yo) = let
    val v = glyph_position_query(p, node)
in
    if ieq(v.position.xAdvance, xa)
        andalso ieq(v.position.yAdvance, ya)
        andalso ieq(v.position.xOffset, xo)
        andalso ieq(v.position.yOffset, yo)
    then
        0
    else
        1
end

implement position_test_flags() =
    @{
        rtl = false,
        ignoreBase = false,
        ignoreLigature = false,
        ignoreMarks = false,
        useMarkSet = false,
        attachment = 0
    }

implement position_test_all() = @{kind = GlyphAll(), mask = 0u}
