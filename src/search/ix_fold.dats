#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "search/ix_fold.sats"

#include "search/private/ix_words/ix_push32.hats"

(* A lead byte 0xC0..0xDF and a continuation byte 0x80..0xBF: their payload bits (the low five
   and the low six) make a code point below 2048. *)
fun decode_utf8_2{b0,b1:int | 192 <= b0; b0 <= 223; 128 <= b1; b1 <= 191}(
    b0: int(b0),
    b1: int(b1)
): natLt(2048) = (b0 - 192) * 64 + (b1 - 128)

(* The small letter of a two-byte capital; every other code point is kept. The ranges, in
   increasing order (decimal): U+0130/0131 (304/305) fold to i; U+00C0..00DE (192..222) without
   U+00D7 (215) + 32; even U+0100..012E (256..302), U+0132..0136 (306..310) and U+014A..0176
   (330..374, which holds U+015E..0160) + 1; odd U+0139..0147 (313..327) + 1; U+0391..03A9
   (913..937) + 32; U+0400..040F (1024..1039) + 80; U+0410..042F (1040..1071) + 32. Each
   shifted code point stays below 2048. *)
fun fold_cp_2(cp: natLt(2048)): natLt(2048) =
    if cp = 304 orelse cp = 305 then
        105
    else if cp < 192 then
        cp
    else if cp <= 222 then
        (if cp = 215 then cp else cp + 32)
    else if cp < 256 then
        cp
    else if cp <= 302 then
        (if cp % 2 = 0 then cp + 1 else cp)
    else if cp < 306 then
        cp
    else if cp <= 310 then
        (if cp % 2 = 0 then cp + 1 else cp)
    else if cp < 313 then
        cp
    else if cp <= 327 then
        (if cp % 2 = 1 then cp + 1 else cp)
    else if cp < 330 then
        cp
    else if cp <= 374 then
        (if cp % 2 = 0 then cp + 1 else cp)
    else if cp < 913 then
        cp
    else if cp <= 937 then
        cp + 32
    else if cp < 1024 then
        cp
    else if cp <= 1039 then
        cp + 80
    else if cp <= 1071 then
        cp + 32
    else
        cp

(* A code point below 128 is one byte, any other (below 2048) two. *)
fun push_cp(dst: &Buf >> _, omap: &Buf >> _, orig: int, cp: natLt(2048)): void =
    if cp < 128 then let
        val () = buf_push(dst, cp)
        val () = ix_push32(omap, orig)
    in
    end else let
        val () = buf_push(dst, 192 + cp / 64)
        val () = ix_push32(omap, orig)
        val () = buf_push(dst, 128 + cp % 64)
        val () = ix_push32(omap, orig)
    in
    end

fun push_raw(dst: &Buf >> _, omap: &Buf >> _, orig: int, b: int): void = let
    val () = buf_push(dst, b)
    val () = ix_push32(omap, orig)
in
end

(* The bytes [p, en) of an owner indexed by its capacity c (en <= c): every read below is
   proven in range, and the offset map keeps the positions in the owner. *)
fun step_copy{c,p,en:nat | p < en; en <= c; c <= SZ_MAX}(
    src: !BufN(c),
    p: int(p),
    en: int(en),
    dst: &Buf >> _,
    omap: &Buf >> _
): [q:int | p < q; q <= en] int(q) = let
    val b0 = bufn_get(src, p)
in
    if b0 >= 65 andalso b0 <= 90 then let
        val () = push_cp(dst, omap, p, b0 + 32)
    in
        p + 1
    end else if b0 >= 192 then (
        if b0 <= 223 then (
            if p + 1 < en then let
                val b1 = bufn_get(src, p + 1)
            in
                if b1 >= 128 then (
                    if b1 <= 191 then let
                        val () = push_cp(dst, omap, p, fold_cp_2(decode_utf8_2(b0, b1)))
                    in
                        p + 2
                    end else
                        (push_raw(dst, omap, p, b0); p + 1)
                ) else
                    (push_raw(dst, omap, p, b0); p + 1)
            end else
                (push_raw(dst, omap, p, b0); p + 1)
        ) else
            (push_raw(dst, omap, p, b0); p + 1)
    ) else
        (push_raw(dst, omap, p, b0); p + 1)
end

fun step_doc{n,t:nat}{p,en:nat | p < en; en <= t}(
    d: !DocOf(n, t),
    p: int(p),
    en: int(en),
    dst: &Buf >> _,
    omap: &Buf >> _
): [q:nat | p < q; q <= en] int(q) = let
    prval () = doc_bounds(d)
    val b0 = doc_byte_at(d, p)
in
    if b0 >= 65 andalso b0 <= 90 then let
        val () = push_cp(dst, omap, p, b0 + 32)
    in
        p + 1
    end else if b0 >= 192 then (
        if b0 <= 223 then (
            if p + 1 < en then let
                val b1 = doc_byte_at(d, p + 1)
            in
                if b1 >= 128 then (
                    if b1 <= 191 then let
                        val () = push_cp(dst, omap, p, fold_cp_2(decode_utf8_2(b0, b1)))
                    in
                        p + 2
                    end else
                        (push_raw(dst, omap, p, b0); p + 1)
                ) else
                    (push_raw(dst, omap, p, b0); p + 1)
            end else
                (push_raw(dst, omap, p, b0); p + 1)
        ) else
            (push_raw(dst, omap, p, b0); p + 1)
    ) else
        (push_raw(dst, omap, p, b0); p + 1)
end

(* Every step consumes at least one of the bytes [p, en). *)
fun fold_loop_copy{c,p,en:nat | p <= en; en <= c; c <= SZ_MAX} .<en-p>. (
    src: !BufN(c),
    p: int(p),
    en: int(en),
    dst: &Buf >> _,
    omap: &Buf >> _
): void =
    if p < en then let
        val nxt = step_copy(src, p, en, dst, omap)
    in
        fold_loop_copy(src, nxt, en, dst, omap)
    end else
        ()

(* The bytes [p, en) of the text (en <= t); every step consumes at least one. *)
fun fold_loop_doc{n,t:nat}{p,en:nat | p <= en; en <= t} .<en-p>. (
    d: !DocOf(n, t),
    p: int(p),
    en: int(en),
    dst: &Buf >> _,
    omap: &Buf >> _
): void =
    if p < en then let
        val nxt = step_doc(d, p, en, dst, omap)
    in
        fold_loop_doc(d, nxt, en, dst, omap)
    end else
        ()

(* The source is read in place through its capacity: it holds bufn_len bytes inside it. *)
implement fold_whole_buf(src, dst, omap) = let
    val () = buf_index_borrow(src)
    val () = fold_loop_copy(src, 0, bufn_len(src), dst, omap)
in
    buf_unindex_borrow(src)
end

implement fold_range_bufn(src, st, en, dst, omap) = fold_loop_copy(src, st, en, dst, omap)

(* The two ends are parsed by the document's gate (text_ix over the t + 1 positions 0..t). *)
implement doc_span(d, st, en) = let
    val t = doc_text_len(d)
    val rs = text_ix(t + 1, st)
in
    if rs.found then let
        val s = rs.at
    in
        if en > t then
            @(s, t)
        else let
            val re = text_ix(t + 1, en)
        in
            if re.found then
                (if s < re.at then @(s, re.at) else @(s, s))
            else
                @(s, s)
        end
    end else
        @(0, 0)
end

implement fold_span_doc(d, st, en, dst, omap) = fold_loop_doc(d, st, en, dst, omap)
