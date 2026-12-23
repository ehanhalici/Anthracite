#include "font/native/shape/native_shape_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun native_shape_run_t(
    b: !Buf,
    info: SfntInfo,
    cache: !NativeShapeCache,
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    text: !NativeShapeText,
    context: ArabicContext,
    scale: NativeShapeScale
): NativeShapeRead = let
    val dir = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(dir, b, info)
    val () = buf_index_borrow(b)
    val r = native_shape_run(dir, b, info, cache, plan, data, text, context, scale)
    val () = buf_unindex_borrow(b)
    val () = sfnt_charmap_free(dir)
in
    r
end

fun native_shape_text_parse_t(
    b: !Buf,
    info: SfntInfo,
    plan: !NativeShapePlan,
    normalization: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarText
): NativeShapeTextRead = let
    val dir = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(dir, b, info)
    val r = native_shape_text_parse(dir, plan, normalization, mcm, source)
    val () = sfnt_charmap_free(dir)
in
    r
end

fun signed(value: int): int =
    if ige(value, WORD16_SIGN_BIT) then
        (value - WORD16_MODULUS)
    else
        value

fun row(p: !GlyphPositioned(1), node: GlyphLinkId, expected: !Buf, index: int): Nat = let
    val v = glyph_position_query(p, node)
    and at = (index * 8)
    val ok =
        ieq(v.core.glyph, ot_fixture_read16(expected, at))
            andalso ieq(v.position.xAdvance, ot_fixture_read16(expected, (at + 2)))
            andalso ieq(v.position.xOffset, signed(ot_fixture_read16(expected, (at + 4))))
            andalso ieq(v.position.yOffset, signed(ot_fixture_read16(expected, (at + 6))))
    val () =
        if ok then
            ()
        else
            println!(
                "event=native_shape_oracle index=",
                index,
                " glyph=",
                v.core.glyph,
                " advance=",
                v.position.xAdvance,
                " x=",
                v.position.xOffset,
                " y=",
                v.position.yOffset
            )
in
    test_miss(ok)
end

fun rows{n:nat} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    expected: !Buf,
    index: int,
    node: GlyphLinkId,
    acc: Nat
): Nat =
    if left = 0 then
        (acc + test_miss(ieq(node, ~1)))
    else let
        val v = glyph_position_query(p, node)
    in
        rows(
            left - 1,
            p,
            expected,
            (index + 1),
            v.links.next,
            (acc + row(p, node, expected, index))
        )
    end

fun check(p: !GlyphPositioned(1), words: string): Nat = let
    val expected = ot_fixture_words(words)
    val count = ((buf_len(expected) - 8) / 8)
    val meta = glyph_position_meta(p)
    val n = airlock_int(count)
    val errors = (
        if ieq(meta.live, count) then (
            if n >= 0 then
                rows(n, p, expected, 0, meta.head, 0)
            else
                1
        ) else
            1
    ): Nat
    val () = buf_free(expected)
in
    errors
end

fun shaped(
    face: !SfntFace,
    cache: !NativeShapeCache,
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    text: !NativeShapeText,
    words: string
): Nat = let
    val+ SfntFace(b, info, _) = face
in
    case+ native_shape_run_t(
        b,
        info,
        cache,
        plan,
        data,
        text,
        @{before = BoundaryNone(), after = BoundaryNone()},
        @{xPpem = 16, yPpem = 16}
    ) of
    | ~NativeShapeRejected(e) => 1
    | ~NativeShapeAccepted(p) => let
            val errors: Nat = check(p, words)
            val () = glyph_position_dispose(p)
        in
            errors
        end
end

fun image_short(r: NativeShapeRead): bool =
    case+ r of
    | ~NativeShapeAccepted(p) => let
            val () = glyph_position_dispose(p)
        in
            false
        end
    | ~NativeShapeRejected(e) =>
        case+ e.reason of
        | NativeShapeImage() => true
        | NativeShapeFace() => false
        | NativeShapeNominal() => false
        | NativeShapeSubstitution() => false
        | NativeShapePositioning() => false

(* A run over an image shorter than the one the cache was parsed from is refused by its reason. *)
fun shortened(
    face: !SfntFace,
    cache: !NativeShapeCache,
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    text: !NativeShapeText
): Nat = let
    val+ SfntFace(b, info, _) = face
    val dir = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(dir, b, info)
    val short = buf_make(16)
    val () = buf_index_borrow(short)
    val r = native_shape_run(
        dir,
        short,
        info,
        cache,
        plan,
        data,
        text,
        @{before = BoundaryNone(), after = BoundaryNone()},
        @{xPpem = 16, yPpem = 16}
    )
    val () = buf_unindex_borrow(short)
    val () = buf_free(short)
    val () = sfnt_charmap_free(dir)
in
    test_miss(image_short(r))
end

implement native_test_example(face, cache, plan, data, normalization, mcm, source, words) = let
    val bytes = nominal_test_bytes(source)
    val text = nominal_test_decode(bytes)
    val+ SfntFace(b, info, _) = face
    val errors = (
        case+ native_shape_text_parse_t(b, info, plan, normalization, mcm, text) of
        | ~NativeTextRejected(e) => 1
        | ~NativeTextAccepted(view) => let
                val result: Nat =
                    shaped(face, cache, plan, data, view, words)
                        + shortened(face, cache, plan, data, view)
                val () = native_shape_text_dispose(view)
            in
                result
            end
    ): Nat
    val () = scalar_dispose(text)
    and () = buf_free(bytes)
in
    errors
end
