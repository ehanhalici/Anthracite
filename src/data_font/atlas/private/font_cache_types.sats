datatype FontCacheKind = CacheCodepoint | CachePrimaryGlyph | CacheFallbackGlyph | CacheSymbolGlyph
(* Face identity is the owning Font's primary/fallback/symbol slot. Face replacement
   invalidates all entries; ppem is explicit even though size changes clear it. *)
typedef FontCacheKey = @{kind=FontCacheKind,value=int,ppem=int}
