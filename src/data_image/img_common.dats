#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "data_image/img_common.sats"

primplement row_fit{h,w,a,y,rb}(pf, pfy) = let
    prval pf1 = mul_add_const{1}(pfy)
    prval pfv = mul_make{h - (y + 1),w}()
    prval () = mul_nat_nat_nat(pfv)
    prval pfs = mul_distribute2(pf1, pfv)
    prval () = mul_isfun(pf, pfs)
in
end

implement append_rgba_pixel(b, r, g, bl, a) = let
    val () = buf_push(b, r)
    val () = buf_push(b, g)
    val () = buf_push(b, bl)
in
    buf_push(b, a)
end

(* The text is the decoder's as before. *)
implement decode_reject_line(r) =
    case+ r of
    | LineBmpHeader() => "event=bmp_decode status=rejected reason=invalid_header_field"
    | LinePngStream() => "event=png_decode status=rejected reason=invalid_stream"

implement decoded_sizes(dec, wout, hout) =
    case+ dec of
    | ~DecodedPixels(w, h, px) => let
            val () = wout := w
            val () = hout := h
        in
            px
        end
    | ~DecodedRejected(px) => let
            val () = wout := 0
            val () = hout := 0
        in
            px
        end
    | ~DecodedRejectedFor(_, px) => let
            val () = wout := 0
            val () = hout := 0
        in
            px
        end

macdef HEX_ROW_DIGITS = 64

(* The C side stops at the end of a shorter row. *)
implement push_hex_row(digits, row) = buf_push_cstr_range(digits, row, 0, HEX_ROW_DIGITS)

fun push_hex_pairs{n,p:nat | p <= n; n <= SZ_MAX} .<n-p>. (
    out: &Buf >> _,
    digits: !Buf,
    p: int(p),
    n: int(n)
):<1> void =
    if n - p < 2 then
        ()
    else let
        val @(byte, _) = text_hex_span(digits, p, p + 2)
        val () = buf_push(out, byte)
    in
        push_hex_pairs(out, digits, p + 2, n)
    end

implement hex_file(digits, capacity) = let
    var out = buf_make(capacity)
    val () = push_hex_pairs(out, digits, 0, buf_len(digits))
    val () = buf_free(digits)
in
    out
end
