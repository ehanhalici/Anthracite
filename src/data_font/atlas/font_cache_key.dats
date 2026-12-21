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

(* (17 * v + 3) mod 1024 through the remainder of v: 17 * r + 3 < 17411 needs no overflow test. *)
implement font_cache_hash(key) = (17 * (key.value % 1024) + 3) % 1024

implement font_cache_matches(row, key) =
    row.used = 1
        andalso row.value = key.value
        andalso row.kind = font_cache_kind_code(key.kind)
        andalso row.ppem = key.ppem
        andalso row.style = font_cache_style_code(key.style)
