#include "font/native/text/native_pipeline_test.hats"
#include "support/test_errors.hats"
staload "font/opentype/tables/opentype_fixture.sats"

fun native_shape_cache_parse_t(b: !Buf, info: SfntInfo, font: int): NativeShapeCacheRead = let
    val () = buf_index_borrow(b)
    val r = native_shape_cache_parse(b, info, font)
    val () = buf_unindex_borrow(b)
in
    r
end

fun native_text_item_shape_t(
    b: !Buf,
    info: SfntInfo,
    cache: !NativeShapeCache,
    assets: !NativeTextAssets,
    analysis: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale
): NativeItemShapeRead = let
    val dir = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(dir, b, info)
    val () = buf_index_borrow(b)
    val r = native_text_item_shape(
        dir,
        b,
        info,
        cache,
        assets,
        analysis,
        contexts,
        item,
        language,
        masks,
        scale
    )
    val () = buf_unindex_borrow(b)
    val () = sfnt_charmap_free(dir)
in
    r
end

fun expected(row: NativeTextItem): string =
    if ieq(row.level, 0) then
        "0120 0269 0000 0000 0003 0269 0000 0000 00F2 0269 0000 0000 0003 0269 0000 0000"
    else
        "000E 0317 0000 0000 0141 0000 013B FFE0 0174 0000 011E FEEC 017A 0000 0110 FF53"

fun signed(value: int): int =
    if ige(value, WORD16_SIGN_BIT) then
        isub(value, WORD16_MODULUS)
    else
        value

fun matches(
    run: !GlyphPositioned(1),
    node: int,
    words: !Buf,
    index: int,
    item: NativeTextItem
): bool = let
    val v = glyph_position_query(run, node)
    val at = imul(index, 8)
in
    ieq(v.core.glyph, ot_fixture_read16(words, at))
        andalso ieq(v.position.xAdvance, ot_fixture_read16(words, (at + 2)))
        andalso ieq(v.position.xOffset, signed(ot_fixture_read16(words, (at + 4))))
        andalso ieq(v.position.yOffset, signed(ot_fixture_read16(words, (at + 6))))
        andalso ige(v.core.sourceStart, item.sourceStart)
        andalso ile(v.core.sourceEnd, item.sourceEnd)
end

fun rows{n:nat} .<n>. (
    left: int(n),
    run: !GlyphPositioned(1),
    words: !Buf,
    index: int,
    node: int,
    item: NativeTextItem
): bool =
    if left = 0 then
        ieq(node, ~1)
    else let
        val v = glyph_position_query(run, node)
    in
        matches(run, node, words, index, item)
            andalso rows(left - 1, run, words, (index + 1), v.links.next, item)
    end

fun checked(run: GlyphPositioned(1), item: NativeTextItem): Nat = let
    val words = ot_fixture_words(expected(item))
    val meta = glyph_position_meta(run)
    val ok = ieq(meta.live, 4) andalso rows(4, run, words, 0, meta.head, item)
    val () = glyph_position_dispose(run)
    and () = buf_free(words)
in
    test_miss(ok)
end

fun shaped{kA:nat}(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(kA),
    contexts: !NativeTextContexts,
    face: !SfntFace,
    cache: !NativeShapeCache,
    item: NativeTextItem
): Nat = let
    val+ SfntFace(b, info, _) = face
    val masks: OtShapeMasks = @{initial = 1u, medial = 2u, final = 4u, isolated = 8u, mirror = 16u}
in
    case+ native_text_item_shape_t(
        b,
        info,
        cache,
        assets,
        a,
        contexts,
        item,
        ShapeDefaultLanguage(),
        masks,
        @{xPpem = 16, yPpem = 16}
    ) of
    | ~NativeItemUnsupported(s) => 1
    | ~NativeItemPlanError(e) => 1
    | ~NativeItemTextError(e) => 1
    | ~NativeItemRunError(e) => 1
    | ~NativeItemShaped(run) => checked(run, item)
end

fun itemized_pair{kA:nat}{n:nat}{c:pos}(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(kA),
    contexts: !NativeTextContextsOf(c),
    items: NativeTextItemsOf(n),
    latin: !SfntFace,
    lc: !NativeShapeCache,
    arabic: !SfntFace,
    ac: !NativeShapeCache
): Nat = let
    val count = native_text_items_count(items)
    val errors = (
        if count = 2 then
            shaped(assets, a, contexts, latin, lc, native_text_items_at(items, 0))
                + shaped(assets, a, contexts, arabic, ac, native_text_items_at(items, 1))
        else
            1
    ): Nat
    val () = native_text_items_dispose(items)
in
    errors
end

fun itemized{k:nat}{c:pos}(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(k),
    contexts: !NativeTextContextsOf(c),
    latin: !SfntFace,
    lc: !NativeShapeCache,
    arabic: !SfntFace,
    ac: !NativeShapeCache
): Nat =
    case+ native_text_items_make(a) of
    | ~NativeItemsRejected(e) => 1
    | ~NativeItemsAccepted(items) =>
        itemized_pair(assets, a, contexts, items, latin, lc, arabic, ac)

fun analyzed{k:nat}(
    assets: !NativeTextAssets,
    a: NativeTextAnalysisOf(k),
    latin: !SfntFace,
    lc: !NativeShapeCache,
    arabic: !SfntFace,
    ac: !NativeShapeCache
): Nat = let
    val errors = (
        case+ native_text_context_make(assets, a) of
        | ~NativeContextRejected(e) => 1
        | ~NativeContextAccepted(contexts) => let
                val result: Nat = itemized(assets, a, contexts, latin, lc, arabic, ac)
                val () = native_text_context_dispose(contexts)
            in
                result
            end
    ): Nat
    val () = native_text_analysis_dispose(a)
in
    errors
end

fun cached(
    assets: !NativeTextAssets,
    latin: !SfntFace,
    lc: !NativeShapeCache,
    arabic: !SfntFace
): Nat = let
    val+ SfntFace(b, info, _) = arabic
in
    case+ native_shape_cache_parse_t(b, info, 2) of
    | ~NativeCacheRejected(e) => 1
    | ~NativeCacheAccepted(ac) => let
            val bytes = pipeline_bytes("Ş İ بَّ")
            val errors = (
                case+ native_text_analyze(assets, bytes, buf_len(bytes), AutoLtr()) of
                | ~NativeAnalysisRejected(e) => 1
                | ~NativeAnalysisAccepted(a) => analyzed(assets, a, latin, lc, arabic, ac)
            ): Nat
            val joined = pipeline_joined_case(assets, arabic, ac)
            val () = buf_free(bytes)
            and () = native_shape_cache_dispose(ac)
        in
            errors + joined
        end
end

implement pipeline_shape_cases(assets, latin, arabic) = let
    val+ SfntFace(b, info, _) = latin
in
    case+ native_shape_cache_parse_t(b, info, 1) of
    | ~NativeCacheRejected(e) => 1
    | ~NativeCacheAccepted(lc) => let
            val errors: Nat = cached(assets, latin, lc, arabic)
            val () = native_shape_cache_dispose(lc)
        in
            errors
        end
end
