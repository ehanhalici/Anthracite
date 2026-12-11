staload "data_font/resources/font.sats"

datatype FontCacheKind =
      CacheCodepoint
    | CachePrimaryGlyph
    | CacheFallbackGlyph
    | CacheSymbolGlyph
    | CacheEmojiGlyph

(* Face identity is the owning Font's primary/fallback/symbol/emoji slot. Face replacement
   invalidates all entries; ppem is explicit even though size changes clear it. A strong glyph is
   another bitmap than the regular one of the same id and size: the weight is part of the key. *)
typedef FontCacheKey = @{
    kind = FontCacheKind,
    value = int,
    ppem = int,
    weight = TextWeight
}
