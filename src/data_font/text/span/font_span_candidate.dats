#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_partition.sats"

fn primary(c: FontSpanCandidate):<> bool =
    case+ c of
    | SpanPrimaryCandidate() => true
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fn fallback(c: FontSpanCandidate):<> bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => true
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fn symbol(c: FontSpanCandidate):<> bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => true
    | SpanEmojiCandidate() => false
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fn emoji(c: FontSpanCandidate):<> bool =
    case+ c of
    | SpanPrimaryCandidate() => false
    | SpanFallbackCandidate() => false
    | SpanSymbolCandidate() => false
    | SpanEmojiCandidate() => true
    | SpanMissingCandidate() => false
    | SpanTabCandidate() => false
    | SpanLineEndCandidate() => false

fn missing(c: FontSpanCandidate):<> bool =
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
    case+ code of
    | 1 => @(true, SpanPrimaryCandidate())
    | 2 => @(true, SpanFallbackCandidate())
    | 3 => @(true, SpanSymbolCandidate())
    | 4 => @(true, SpanEmojiCandidate())
    | 5 => @(true, SpanMissingCandidate())
    | 6 => @(true, SpanTabCandidate())
    | 7 => @(true, SpanLineEndCandidate())
    | _ => @(false, SpanMissingCandidate())

fn hard_end(cp: int):<1> bool =
    ieq(cp, 10)
        orelse ieq(cp, 13)
        orelse ieq(cp, 11)
        orelse ieq(cp, 12)
        orelse ieq(cp, 133)
        orelse ieq(cp, 8232)
        orelse ieq(cp, 8233)

(* The symbol face (Greek, math letters), then the emoji face, are the last resorts before a
   visibly missing glyph. *)
fn symbol_or_missing(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
):<1> FontSpanCandidate =
    if font_native_item_covered(f, assets, a, item, GlyphSymbolFace()) then
        SpanSymbolCandidate()
    else if font_native_item_covered(f, assets, a, item, GlyphEmojiFace()) then
        SpanEmojiCandidate()
    else
        SpanMissingCandidate()

fn arabic(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
):<1> FontSpanCandidate =
    if font_native_item_covered(f, assets, a, item, GlyphFallbackFace()) then
        SpanFallbackCandidate()
    else if font_native_item_covered(f, assets, a, item, GlyphPrimaryFace()) then
        SpanPrimaryCandidate()
    else
        symbol_or_missing(f, assets, a, item)

fn common(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
):<1> FontSpanCandidate =
    if font_native_item_covered(f, assets, a, item, GlyphPrimaryFace()) then
        SpanPrimaryCandidate()
    else if font_native_item_covered(f, assets, a, item, GlyphFallbackFace()) then
        SpanFallbackCandidate()
    else
        symbol_or_missing(f, assets, a, item)

implement font_span_level_odd(level) = g0uint_land(g0int2uint_int_uint(level), 1u) <> 0u

fn is_rtl(level: int):<> bool = font_span_level_odd(level)

fn symbol_policy(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem
):<1> FontSpanCandidate =
    if is_rtl(item.level) then
        arabic(f, assets, a, item)
    else
        common(f, assets, a, item)

(* cp is the first scalar of the item. *)
fn scalar_candidate(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    item: NativeTextItem,
    cp: Nat
):<1> FontSpanCandidate =
    if ieq(cp, 9) then
        SpanTabCandidate()
    else if hard_end(cp) then
        SpanLineEndCandidate()
    else if ieq(item.script.code, 1098015074) then
        arabic(f, assets, a, item)
    else
        symbol_policy(f, assets, a, item)

implement font_span_candidate(f, assets, a, item) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    if item.start < scalar_count(text) then
        scalar_candidate(f, assets, a, item, scalar_value_at(text, item.start))
    else
        SpanMissingCandidate() (* the item does not start at a scalar of the analysis: no face covers it *)
end
