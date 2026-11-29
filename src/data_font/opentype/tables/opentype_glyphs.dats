#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_glyphs.sats"

fun valid{n,o,l,h,c,i:nat | o + l <= n; h + 2 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    header: int(h),
    count: int(c),
    glyphs: int,
    i: int(i)
): bool =
    if i >= count then
        true
    else if ige(ot_u16n(b, s, header + 2 * i), glyphs) then
        false
    else
        valid(b, s, header, count, glyphs, i + 1)

implement ot_glyph_array_valid_n(b, s, header, count, glyphs) =
    valid(b, s, header, count, glyphs, 0)

(* The public face: a negative count, a header outside the span or rows past it are a caller's
   bug (callers bound the rows first): the array is reported invalid, visibly, never read. *)
implement ot_glyph_array_valid_in{n,o,l}(b, s, header, count, glyphs) = let
    val h = airlock_int(header)
    val c = airlock_int(count)
in
    if h < 0 then
        false
    else if c < 0 then let
        val () = println!("event=glyph_array status=rejected reason=negative_count")
    in
        false
    end else if h > s.length then
        false
    else if 2 * c > s.length - h then
        false
    else
        valid(b, s, h, c, glyphs, 0)
end

fun valid_bound{n:nat}(b: !BufN(n), s0: OtSpan, header: int, count: int, glyphs: int): bool = let
    val s = ot_span_lift(s0)
in
    if not(ot_span_in(bufn_len(b), s)) then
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
