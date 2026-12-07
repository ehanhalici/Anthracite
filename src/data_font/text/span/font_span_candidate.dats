#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_partition.sats"

fun primary(c: FontSpanCandidate): bool =
    case+ c of
    | SpanPrimaryCandidate() => true
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fun fallback(c: FontSpanCandidate): bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => true
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fun symbol(c: FontSpanCandidate): bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => true
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fun emoji(c: FontSpanCandidate): bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => true
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fun missing(c: FontSpanCandidate): bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => true
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

implement font_span_candidate_same(first, second) =
    case+ first of
    | SpanPrimaryCandidate() => primary(second)
    | SpanFallbackCandidate() => fallback(second)
    | SpanSymbolCandidate() => symbol(second)
    | SpanEmojiCandidate() => emoji(second)
    | SpanMissingCandidate() => missing(second)
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

implement font_span_candidate_code(c) =
    case+ c of
    | SpanPrimaryCandidate() => 1
    | SpanFallbackCandidate() => 2
    | SpanSymbolCandidate() => 3
    | SpanEmojiCandidate() => 4
    | SpanMissingCandidate() => 5
    | SpanTabCandidate() => 6
    | SpanLineEndCandidate() => 7

implement font_span_candidate_of_code(code) =
    if ieq(code, 1) then
        @(true, SpanPrimaryCandidate())
    else if ieq(code, 2) then
        @(true, SpanFallbackCandidate())
    else if ieq(code, 3) then
        @(true, SpanSymbolCandidate())
    else if ieq(code, 4) then
        @(true, SpanEmojiCandidate())
    else if ieq(code, 5) then
        @(true, SpanMissingCandidate())
    else if ieq(code, 6) then
        @(true, SpanTabCandidate())
    else if ieq(code, 7) then
        @(true, SpanLineEndCandidate())
    else
        @(false, SpanMissingCandidate())

fun hard_end(cp: int): bool =
    ieq(cp, 10)
        orelse ieq(cp, 13)
        orelse ieq(cp, 11)
        orelse ieq(cp, 12)
        orelse ieq(cp, 133)
        orelse ieq(cp, 8232)
        orelse ieq(cp, 8233)

(* The symbol face (Greek, math letters), then the emoji face, are the last resorts before a
   visibly missing glyph. *)
fun symbol_or_missing(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
): FontSpanCandidate =
    if font_native_item_covered(f, assets, a, item, GlyphSymbolFace()) then
        SpanSymbolCandidate()
    else if font_native_item_covered(f, assets, a, item, GlyphEmojiFace()) then
        SpanEmojiCandidate()
    else
        SpanMissingCandidate()

fun arabic(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
): FontSpanCandidate =
    if font_native_item_covered(f, assets, a, item, GlyphFallbackFace()) then
        SpanFallbackCandidate()
    else if font_native_item_covered(f, assets, a, item, GlyphPrimaryFace()) then
        SpanPrimaryCandidate()
    else
        symbol_or_missing(f, assets, a, item)

fun common(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
): FontSpanCandidate =
    if font_native_item_covered(f, assets, a, item, GlyphPrimaryFace()) then
        SpanPrimaryCandidate()
    else if font_native_item_covered(f, assets, a, item, GlyphFallbackFace()) then
        SpanFallbackCandidate()
    else
        symbol_or_missing(f, assets, a, item)

implement font_span_level_odd(level) = g0uint_land(g0int2uint_int_uint(level), 1u) <> 0u

fun is_rtl(level: int): bool = font_span_level_odd(level)

fun symbol_policy(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
): FontSpanCandidate =
    if is_rtl(item.level) then
        arabic(f, assets, a, item)
    else
        common(f, assets, a, item)

implement font_span_candidate(f, assets, a, item) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val cp = scalar_value_read(text, item.start)
in
    if cp < 0 then
        SpanMissingCandidate() (* the item does not start at a scalar of the analysis: no face covers it *)
    else if ieq(cp, 9) then
        SpanTabCandidate()
    else if hard_end(cp) then
        SpanLineEndCandidate()
    else if ieq(item.script.code, 1098015074) then
        arabic(f, assets, a, item)
    else
        symbol_policy(f, assets, a, item)
end
