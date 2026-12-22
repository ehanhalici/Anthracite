#include "font/native/text/native_pipeline_note.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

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

fun printing_of(category: int): bool =
    if ieq(category, 26) orelse ieq(category, 24) orelse ieq(category, 25) then
        false
    else
        true

fun mark(kind: GdefGlyphKind): bool =
    case+ kind of
    | GlyphMark() => true
    | GlyphBase() => false
    | GlyphLigature() => false
    | GlyphComponent() => false
    | GlyphUnclassified() => false

fun added(
    v: GlyphView,
    item: NativeTextItem,
    category: !PropertyMap(6),
    stats: PipelineNoteStats
): PipelineNoteStats = let
    val printable =
        printing_of(property_value(category, v.core.scalar)) andalso not(v.core.ignorable)
    val missing = printable andalso ieq(v.core.glyph, 0)
    val invalid =
        ilt(v.core.sourceStart, item.sourceStart) orelse igt(v.core.sourceEnd, item.sourceEnd)
    val marked = mark(v.core.unicodeKind)
in
    @{
        items = stats.items,
        glyphs = (stats.glyphs + 1),
        missing = stats.missing + test_miss(not(missing)),
        spans = stats.spans + test_miss(not(invalid)),
        marks = (stats.marks + test_miss(not marked)),
        advances = stats.advances + test_miss(not(marked andalso ine(v.position.xAdvance, 0))),
        failures = stats.failures
    }
end

fun glyphs{n:nat} .<n>. (
    left: int(n),
    run: !GlyphPositioned(1),
    category: !PropertyMap(6),
    item: NativeTextItem,
    node: GlyphLinkId,
    stats: PipelineNoteStats
): PipelineNoteStats =
    if left = 0 then
        stats
    else let
        val v = glyph_position_query(run, node)
        val next = added(v, item, category, stats)
    in
        glyphs(left - 1, run, category, item, v.links.next, next)
    end

fun counted(
    assets: !NativeTextAssets,
    run: GlyphPositioned(1),
    item: NativeTextItem,
    stats: PipelineNoteStats
): PipelineNoteStats = let
    val+ NativeTextAssets(aux, w, l, e) = assets
    val+ NativeTextAux(base, s, b, br, m) = aux
    val+ NativeTextBase(data, n, mcm) = base
    val+ NativeShapeData(db, category, ignored, joining) = data
    val meta = glyph_position_meta(run)
    val live = airlock_int(meta.live)
    val next = (
        if live >= 0 then
            glyphs(live, run, category, item, meta.head, stats)
        else
            @{
                items = stats.items,
                glyphs = stats.glyphs,
                missing = stats.missing,
                spans = stats.spans,
                marks = stats.marks,
                advances = stats.advances,
                failures = stats.failures + 1
            }
    ): PipelineNoteStats
    val () = glyph_position_dispose(run)
in
    next
end

fun failed(stats: PipelineNoteStats): PipelineNoteStats =
    @{
        items = stats.items,
        glyphs = stats.glyphs,
        missing = stats.missing,
        spans = stats.spans,
        marks = stats.marks,
        advances = stats.advances,
        failures = stats.failures + 1
    }

fun shaped(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    face: !SfntFace,
    cache: !NativeShapeCache,
    item: NativeTextItem,
    stats: PipelineNoteStats
): PipelineNoteStats = let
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
    | ~NativeItemShaped(run) => counted(assets, run, item, stats)
    | ~NativeItemUnsupported(s) => failed(stats)
    | ~NativeItemPlanError(e) => failed(stats)
    | ~NativeItemTextError(e) => failed(stats)
    | ~NativeItemRunError(e) => failed(stats)
end

fun walk{m,n,i:nat | i + m <= n} .<m>. (
    left: int(m),
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    items: !NativeTextItemsOf(n),
    latin: !SfntFace,
    lc: !NativeShapeCache,
    arabic: !SfntFace,
    ac: !NativeShapeCache,
    index: int(i),
    stats: PipelineNoteStats
): PipelineNoteStats =
    if left = 0 then
        stats
    else let
        val item = native_text_items_at(items, index)
        val next =
            if ieq(item.script.code, 1098015074) then
                shaped(assets, a, contexts, arabic, ac, item, stats)
            else
                shaped(assets, a, contexts, latin, lc, item, stats)
    in
        walk(left - 1, assets, a, contexts, items, latin, lc, arabic, ac, index + 1, next)
    end

implement pipeline_note_walk(assets, a, contexts, items, latin, lc, arabic, ac) = let
    val count = native_text_items_count(items)
in
    walk(
        count,
        assets,
        a,
        contexts,
        items,
        latin,
        lc,
        arabic,
        ac,
        0,
        @{items = count, glyphs = 0, missing = 0, spans = 0, marks = 0, advances = 0, failures = 0}
    )
end
