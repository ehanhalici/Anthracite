#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/private/font_native_owner.sats"
staload "data_font/resources/font_owner.sats"
staload "data_font/atlas/font_glyph_id.sats"

(* A byte past the logical length reads as ~1 (buf_peek), so one more than the byte is a non-negative word of 0..256.
   The walk counts left down to 0 and reads the byte at len - left (a subtraction of two naturals), so no
   running index is incremented. The hash is reduced modulo 8192 at every step: h stays below 8192, and
   31 * h + 256 is far below the int range. *)
fun hash{L,n:nat | n <= L} .<n>. (
    len: int(L),
    left: int(n),
    b: !Buf,
    h: natLt(8192)
):<1> natLt(8192) =
    if left = 0 then
        h
    else
        hash(len, left - 1, b, (h * 31 + (buf_peek(b, len - left) + 1)) % 8192)

implement font_text_metric_key(f, b, n, px) = let
    val p = font_native_current(f, GlyphPrimaryFace())
    val a = font_native_current(f, GlyphFallbackFace())
    val y = font_native_current(f, GlyphSymbolFace())
    val e = font_native_current(f, GlyphEmojiFace())
in
    @{
        length = n,
        px = px,
        primary = p.font,
        fallback = a.font,
        symbol = y.font,
        emoji = e.font,
        primaryGeneration = p.generation,
        fallbackGeneration = a.generation,
        symbolGeneration = y.generation,
        emojiGeneration = e.generation,
        bucket = hash(n, n, b, 0)
    }
end

fun bytes{a:pos | a <= SZ_MAX}{n,o,i:nat | o + i + n <= a} .<n>. (
    left: int(n),
    arena: !BufN(a),
    b: !Buf,
    offset: int(o),
    i: int(i)
):<1> bool =
    if left = 0 then
        true
    else
        bufn_get(arena, offset + i) = buf_peek(b, i)
            andalso bytes(left - 1, arena, b, offset, i + 1)

implement font_text_metric_matches{b,a}{l}(t, arena, b, k, slot) = let
    val row = arrayptr_get_at<MetricRow(a)>(t, i2sz(slot))
in
    row.taken
        andalso row.length = k.length
        andalso row.px = k.px
        andalso row.primaryGeneration = k.primaryGeneration
        andalso row.fallbackGeneration = k.fallbackGeneration
        andalso row.primary = k.primary
        andalso row.fallback = k.fallback
        andalso row.symbol = k.symbol
        andalso row.symbolGeneration = k.symbolGeneration
        andalso row.emoji = k.emoji
        andalso row.emojiGeneration = k.emojiGeneration
        andalso bytes(row.length, arena, b, row.offset, 0)
end
