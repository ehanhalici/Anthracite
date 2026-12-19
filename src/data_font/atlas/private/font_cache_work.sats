staload "data_font/resources/font.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_storage.sats"

(* The stored kind tag: CacheCodepoint 0 .. CacheEmojiGlyph 4. *)
fun font_cache_kind_code(kind: FontCacheKind):<> [r:int | r >= 0; r <= 4] int(r)
(* The stored style tag (field 11 of a slot): FaceRegular 0, FaceStrong 1, FaceItalic 2,
   FaceLight 3. *)
fun font_cache_style_code(style: FaceStyle):<> [r:int | r >= 0; r <= 3] int(r)
fun font_cache_hash(key: FontCacheKey):<1> CacheSlot
fun font_cache_matches(f: !Font, slot: CacheSlot, key: FontCacheKey):<1> bool
fun font_cache_read(f: !Font, slot: CacheSlot, g: &gmet >> _):<1> void
fun font_cache_write(f: !Font, slot: CacheSlot, key: FontCacheKey, g: &gmet):<1> void
fun font_cache_find(f: !Font, key: FontCacheKey):<1> CacheSlot
