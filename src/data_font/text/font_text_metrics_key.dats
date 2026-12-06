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
fun hash{L,n:nat | n <= L} .<n>. (len: int(L), left: int(n), b: !Buf, h: natLt(8192)): natLt(8192) =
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

(* Slot w of the table: slot < 4*b and field < 13 give word 13*slot+field < 52*b. *)
fun word{b:pos | 208 * b <= SZ_MAX}{s,f:nat | s < 4 * b; f < 13}(
    t: !BufN(208 * b),
    nb: int(b),
    slot: int(s),
    field: int(f)
): I32 = bufn_get32(t, 13 * slot + field)

fun bytes{a:pos | a <= SZ_MAX}{n,o,i:nat | o + i + n <= a} .<n>. (
    left: int(n),
    arena: !BufN(a),
    b: !Buf,
    offset: int(o),
    i: int(i)
): bool =
    if left = 0 then
        true
    else
        ieq(bufn_get(arena, offset + i), buf_peek(b, i))
            andalso bytes(left - 1, arena, b, offset, i + 1)

(* The stored offset is table data: it is read once as a word and range-checked against the arena
   (0 <= offset <= a, then the key length against what is left of the arena); the arena bytes are then proven. *)
fun arena_match{b,a:pos | 208 * b <= SZ_MAX; a <= SZ_MAX}(
    t: !BufN(208 * b),
    nb: int(b),
    arena: !BufN(a),
    na: int(a),
    b: !Buf,
    length: Sz,
    slot: natLt(4 * b)
): bool = let
    val offset = word(t, nb, slot, 1)
in
    if offset >= 0 then (
        if offset <= na then (
            if length <= na - offset then
                bytes(length, arena, b, offset, 0)
            else
                false
        ) else
            false
    ) else
        false
end

implement font_text_metric_matches(t, nb, arena, na, b, k, slot) =
    ieq(word(t, nb, slot, 0), 1)
        andalso ieq(word(t, nb, slot, 2), k.length)
        andalso ieq(word(t, nb, slot, 3), k.px)
        andalso ieq(word(t, nb, slot, 4), k.primaryGeneration)
        andalso ieq(word(t, nb, slot, 5), k.fallbackGeneration)
        andalso ieq(word(t, nb, slot, 6), k.primary)
        andalso ieq(word(t, nb, slot, 7), k.fallback)
        andalso ieq(word(t, nb, slot, 9), k.symbol)
        andalso ieq(word(t, nb, slot, 10), k.symbolGeneration)
        andalso ieq(word(t, nb, slot, 11), k.emoji)
        andalso ieq(word(t, nb, slot, 12), k.emojiGeneration)
        andalso arena_match(t, nb, arena, na, b, k.length, slot)
