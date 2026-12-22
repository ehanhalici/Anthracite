#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"

(* The glyph count is only compared with the words, so it stays the caller's plain number. *)
fun valid{n,o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h + 2 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount,
    i: int(i)
):<1> bool =
    if i >= count then
        true
    else if ot_u16_at(b, s, header + 2 * i) >= glyphs then
        false
    else
        valid(b, s, header, count, glyphs, i + 1)

(* The image index bounds the span: its capacity states that the span is a size. *)
implement ot_glyph_array_valid_n(b, s, header, count, glyphs) = let
    val cap = bufn_capacity(b)
in
    valid(b, s, header, count, glyphs, 0)
end
