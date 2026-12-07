#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "data_font/resources/font_registry.sats"

implement font_span_shape_on(f, assets, a, c, item, options, face) = let
    val masks: OtShapeMasks = @{initial = 1u, medial = 2u, final = 4u, isolated = 8u, mirror = 16u}
    (* Only this Font owns the symbol face, so its own registry id identifies it. *)
    val id =
        case+ face of
        | GlyphPrimaryFace() => options.primary
        | GlyphFallbackFace() => options.fallback
        | GlyphSymbolFace() => font_registry_id(f)
        | GlyphEmojiFace() => font_registry_id(f)
in
    font_shape_native_item(
        f,
        assets,
        a,
        c,
        item,
        face,
        id,
        ShapeDefaultLanguage(),
        masks,
        options.scale
    )
end

implement font_span_shape(f, assets, a, c, item, options) =
    case+ font_span_candidate(f, assets, a, item) of
    | SpanPrimaryCandidate() =>
        font_span_shape_on(f, assets, a, c, item, options, GlyphPrimaryFace())
    | SpanFallbackCandidate() =>
        font_span_shape_on(f, assets, a, c, item, options, GlyphFallbackFace())
    | SpanSymbolCandidate() => font_span_shape_on(f, assets, a, c, item, options, GlyphSymbolFace())
    | SpanEmojiCandidate() => font_span_shape_on(f, assets, a, c, item, options, GlyphEmojiFace())
    | SpanMissingCandidate() => FontNativeNoFace()
    | SpanTabCandidate() => FontNativeNoFace()
    | SpanLineEndCandidate() => FontNativeNoFace()
