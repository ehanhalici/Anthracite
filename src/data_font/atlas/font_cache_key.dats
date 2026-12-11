#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/atlas/private/font_cache_work.sats"
staload "data_font/private/font_math.sats"

implement font_cache_kind_code(kind) =
    case+ kind of
    | CacheCodepoint() => 0
    | CachePrimaryGlyph() => 1
    | CacheFallbackGlyph() => 2
    | CacheSymbolGlyph() => 3
    | CacheEmojiGlyph() => 4

implement font_cache_style_code(style) =
    case+ style of
    | FaceRegular() => 0
    | FaceStrong() => 1
    | FaceItalic() => 2
    | FaceLight() => 3

(* (17 * v + 3) mod 1024 through the Euclidean remainder of v: 17 * r + 3 < 17411 needs no
   overflow test, and the slot is the remainder of that natural. *)
implement font_cache_hash(key) = let
    val r = font_mod(key.value, 1024)
in
    (17 * r + 3) % 1024
end

implement font_cache_matches(f, slot, key) =
    ieq(cache_i(f, slot, 0), 1)
        andalso ieq(cache_i(f, slot, 1), key.value)
        andalso ieq(cache_i(f, slot, 9), font_cache_kind_code(key.kind))
        andalso ieq(cache_i(f, slot, 10), key.ppem)
        andalso ieq(cache_i(f, slot, 11), font_cache_style_code(key.style))
