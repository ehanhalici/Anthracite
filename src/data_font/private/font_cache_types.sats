staload "data_font/resources/font.sats"

datatype FontCacheKind =
      CacheCodepoint
    | CachePrimaryGlyph
    | CacheFallbackGlyph
    | CacheSymbolGlyph
    | CacheEmojiGlyph

(* Face identity is the owning Font's primary/fallback/symbol/emoji slot. Face replacement
   invalidates all entries; ppem is explicit even though size changes clear it. A strong glyph is
   another bitmap than the regular one of the same id and size: the style is part of the key (a
   glyph drawn as the regular one, an italic or light glyph of a face with no such style face, is
   keyed regular and shares its entry). *)
(* value is the code point of a CacheCodepoint entry, else the glyph id in its face. *)
typedef FontCacheKey = @{
    kind = FontCacheKind,
    value = Nat,
    ppem = FontPx,
    style = FaceStyle
}
