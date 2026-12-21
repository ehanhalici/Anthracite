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

(* The one gate of a glyph array of a parse that proves its rows: the image index bounds the span. *)
implement ot_glyph_array_valid_n(b, s, header, count, glyphs) = let
    val cap = bufn_capacity(b)
in
    valid(b, s, header, count, glyphs, 0)
end

(* The public face: a negative count, a header outside the span or rows past it are a caller's
   bug (callers bound the rows first): the array is reported invalid, visibly, never read. *)
fn rows_in{n,o,l,h,c:nat | o + l <= n; o + l <= SZ_MAX; h <= l; c <= (l - h) / 2}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool = valid(b, s, header, count, glyphs, 0)

(* The header and count are a parse's numbers with no bound: each is compared once here. *)
implement ot_glyph_array_valid_in{n,o,l}{h,c}(b, s, h, c, glyphs) = let
    val cap = bufn_capacity(b)
in
    if h < 0 then
        false
    else if c < 0 then let
        val () = println!("event=glyph_array status=rejected reason=negative_count")
    in
        false
    end else if h > s.length then
        false
    else if c > (s.length - h) / 2 then
        false
    else
        rows_in(b, s, h, c, glyphs)
end

fn valid_bound{n:nat}{h,c:int}(
    b: !BufN(n),
    s0: OtSpan,
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    if not(ot_span_in(m, s)) then
        false
    else
        ot_glyph_array_valid_in(b, s, header, count, glyphs)
end

implement ot_glyph_array_valid(b, s, header, count, glyphs) = let
    val () = buf_index_borrow(b)
    val r = valid_bound(b, s, header, count, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end
