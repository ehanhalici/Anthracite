staload "data_font/resources/font.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_storage.sats"

(* The stored kind tag: CacheCodepoint 0 .. CacheEmojiGlyph 4. *)
fun font_cache_kind_code(kind: FontCacheKind): [r:int | r >= 0; r <= 4] int(r)
(* The stored weight tag (field 11 of a slot): WeightRegular 0, WeightStrong 1. *)
fun font_cache_weight_code(weight: TextWeight): [r:int | r >= 0; r <= 1] int(r)
fun font_cache_hash(key: FontCacheKey): CacheSlot
fun font_cache_matches(f: !Font, slot: CacheSlot, key: FontCacheKey): bool
fun font_cache_read(f: !Font, slot: CacheSlot, g: &gmet >> _): void
fun font_cache_write(f: !Font, slot: CacheSlot, key: FontCacheKey, g: &gmet): void
fun font_cache_find(f: !Font, key: FontCacheKey): CacheSlot
