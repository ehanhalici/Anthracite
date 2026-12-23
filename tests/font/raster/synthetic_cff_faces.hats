(* The CFF faces of the FreeType parity test: every one holds the same glyphs, under another
   FontMatrix. *)

(* A 16.16 operand: whole + parts / 65536. *)
fun cs_fixed(b: &Buf >> _, whole: int, parts: int): void = let
    val () = put8(b, 255)
    val () = put16(b, whole)
in
    put16(b, parts)
end

fun cs_op2(b: &Buf >> _, code: int): void = let
    val () = put8(b, 12)
in
    put8(b, code)
end

(* Fractions of a unit: every point falls between two units, on either side of zero, and the start
   and the turns of a curve too. *)
fun glyph_fractions(b: &Buf >> _): void = let
    val () = cs_fixed(b, 10, 32768)
    val () = cs_fixed(b, 20, 49152)
    val () = put8(b, 21)
    val () = cs_fixed(b, 300, 32768)
    val () = cs_fixed(b, ~41, 16384)
    val () = cs_fixed(b, ~1, 1)
    val () = cs_fixed(b, 250, 65535)
    val () = put8(b, 5)
    val () = cs_fixed(b, ~400, 21845)
    val () = cs_fixed(b, 10, 32767)
    val () = cs_fixed(b, 33, 32769)
    val () = cs_fixed(b, 100, 100)
    val () = cs_fixed(b, ~7, 65000)
    val () = cs_fixed(b, ~500, 40000)
    val () = put8(b, 8)
in
    cs_endchar(b)
end

(* Contours that come back to their start: by a line, by a curve, one that never leaves it, then
   short of it by less than a step of the drawing and by a quarter of a unit. *)
fun glyph_closed(b: &Buf >> _): void = let
    val () = cs_move(b, 100, 100)
    val () = cs_line(b, 200, 0)
    val () = cs_line(b, 0, 200)
    val () = cs_line(b, ~200, ~200)
    val () = cs_move(b, 400, 0)
    val () = cs_line(b, 100, 0)
    val () = cs_num(b, 0)
    val () = cs_num(b, 100)
    val () = cs_num(b, ~100)
    val () = cs_num(b, 0)
    val () = cs_num(b, 0)
    val () = cs_num(b, ~100)
    val () = put8(b, 8)
    val () = cs_move(b, 0, 200)
    val () = cs_fixed(b, 0, 9)
    val () = cs_num(b, 0)
    val () = put8(b, 5)
    val () = cs_move(b, 0, 100)
    val () = cs_line(b, 90, 0)
    val () = cs_line(b, 0, 90)
    val () = cs_fixed(b, ~90, 12)
    val () = cs_num(b, ~90)
    val () = put8(b, 5)
    val () = cs_move(b, ~300, 100)
    val () = cs_line(b, 80, 0)
    val () = cs_line(b, 0, 80)
    val () = cs_fixed(b, ~80, 16384)
    val () = cs_num(b, ~80)
    val () = put8(b, 5)
in
    cs_endchar(b)
end

(* Lines of no length and moves alone record nothing; a glyph may start without a move. *)
fun glyph_bare(b: &Buf >> _): void = let
    val () = cs_line(b, 0, 0)
    val () = cs_line(b, 120, 0)
    val () = cs_line(b, 0, 0)
    val () = cs_line(b, 0, 130)
    val () = cs_move(b, 10, 10)
    val () = cs_move(b, 50, 50)
    val () = cs_line(b, 0, 0)
    val () = cs_line(b, 60, 7)
    val () = cs_line(b, ~7, 60)
    val () = cs_move(b, 500, 500)
in
    cs_endchar(b)
end

(* The operators that compute: each pair of results is a line. *)
fun glyph_arithmetic(b: &Buf >> _): void = let
    val () = cs_move(b, 50, 50)
    val () = cs_num(b, 30)
    val () = cs_num(b, 41)
    val () = cs_op2(b, 10) (* add: 71 *)
    val () = cs_num(b, 10)
    val () = cs_num(b, 33)
    val () = cs_op2(b, 11) (* sub: -23 *)
    val () = put8(b, 5)
    val () = cs_num(b, 700)
    val () = cs_num(b, 3)
    val () = cs_op2(b, 12) (* div: 233.33 *)
    val () = cs_num(b, ~77)
    val () = cs_op2(b, 9) (* abs: 77 *)
    val () = put8(b, 5)
    val () = cs_num(b, 55)
    val () = cs_op2(b, 14) (* neg: -55 *)
    val () = cs_fixed(b, 1, 32768)
    val () = cs_fixed(b, 40, 16384)
    val () = cs_op2(b, 24) (* mul: 60.375 *)
    val () = put8(b, 5)
    val () = cs_num(b, 200)
    val () = cs_op2(b, 26) (* sqrt: 14.14 *)
    val () = cs_num(b, 9)
    val () = cs_num(b, 8)
    val () = cs_op2(b, 18) (* drop *)
    val () = put8(b, 5)
in
    cs_endchar(b)
end

(* The operators that choose, store and reorder. *)
fun glyph_stack(b: &Buf >> _): void = let
    val () = cs_move(b, 60, 40)
    val () = cs_num(b, 90)
    val () = cs_num(b, 3)
    val () = cs_op2(b, 20) (* put 90 at 3 *)
    val () = cs_num(b, 3)
    val () = cs_op2(b, 21) (* get: 90 *)
    val () = cs_num(b, 31)
    val () = cs_op2(b, 21) (* get of a word never put: 0 *)
    val () = put8(b, 5)
    val () = cs_num(b, 11)
    val () = cs_num(b, 22)
    val () = cs_num(b, 1)
    val () = cs_num(b, 2)
    val () = cs_op2(b, 22) (* ifelse: 11 *)
    val () = cs_num(b, 33)
    val () = cs_num(b, 44)
    val () = cs_num(b, 2)
    val () = cs_num(b, 1)
    val () = cs_op2(b, 22) (* ifelse: 44 *)
    val () = put8(b, 5)
    val () = cs_num(b, 15)
    val () = cs_op2(b, 27) (* dup: 15 15 *)
    val () = put8(b, 5)
    val () = cs_num(b, 12)
    val () = cs_num(b, ~70)
    val () = cs_op2(b, 28) (* exch: -70 12 *)
    val () = put8(b, 5)
    val () = cs_num(b, 1)
    val () = cs_num(b, 2)
    val () = cs_num(b, 3)
    val () = cs_num(b, 4)
    val () = cs_num(b, 4)
    val () = cs_num(b, 1)
    val () = cs_op2(b, 30) (* roll of all four *)
    val () = cs_num(b, 3)
    val () = cs_num(b, ~1)
    val () = cs_op2(b, 30) (* roll of three *)
    val () = cs_num(b, 2)
    val () = cs_op2(b, 29) (* index *)
    val () = cs_num(b, ~5)
    val () = cs_op2(b, 29) (* index of the top *)
    val () = put8(b, 5)
in
    cs_endchar(b)
end

(* The truths, times 40 so that they show; then a reserved operator, which clears the stack. *)
fun glyph_truths(b: &Buf >> _): void = let
    val () = cs_move(b, 70, 30)
    val () = cs_num(b, 4)
    val () = cs_num(b, 0)
    val () = cs_op2(b, 3) (* and: 0 *)
    val () = cs_num(b, 4)
    val () = cs_num(b, 0)
    val () = cs_op2(b, 4) (* or: 1 *)
    val () = cs_num(b, 40)
    val () = cs_op2(b, 24)
    val () = put8(b, 5)
    val () = cs_num(b, 0)
    val () = cs_op2(b, 5) (* not: 1 *)
    val () = cs_num(b, 40)
    val () = cs_op2(b, 24)
    val () = cs_num(b, 6)
    val () = cs_num(b, 6)
    val () = cs_op2(b, 15) (* eq: 1 *)
    val () = put8(b, 5)
    val () = cs_num(b, 500)
    val () = cs_op2(b, 0) (* dotsection *)
    val () = cs_line(b, ~30, 80)
in
    cs_endchar(b)
end

(* The flex operators over fractions. *)
fun glyph_flex(b: &Buf >> _): void = let
    val () = cs_move(b, 20, 200)
    val () = cs_fixed(b, 50, 32768)
    val () = cs_fixed(b, 40, 1)
    val () = cs_fixed(b, 12, 45000)
    val () = cs_fixed(b, 60, 32767)
    val () = cs_fixed(b, 30, 32769)
    val () = cs_fixed(b, 45, 100)
    val () = cs_fixed(b, 55, 60000)
    val () = cs_op2(b, 34) (* hflex *)
    val () = cs_line(b, 0, ~150)
    val () = cs_num(b, ~50)
    val () = cs_num(b, 5)
    val () = cs_num(b, ~50)
    val () = cs_num(b, ~20)
    val () = cs_fixed(b, ~30, 32768)
    val () = cs_num(b, 2)
    val () = cs_num(b, ~30)
    val () = cs_num(b, 4)
    val () = cs_num(b, ~40)
    val () = cs_num(b, 6)
    val () = cs_fixed(b, ~44, 9000)
    val () = cs_op2(b, 37) (* flex1 *)
in
    cs_endchar(b)
end

#define PARITY_GLYPHS 8

fun parity_glyph(k: int, b: &Buf >> _): void =
    if k = 1 then
        glyph_fractions(b)
    else if k = 2 then
        glyph_closed(b)
    else if k = 3 then
        glyph_bare(b)
    else if k = 4 then
        glyph_arithmetic(b)
    else if k = 5 then
        glyph_stack(b)
    else if k = 6 then
        glyph_truths(b)
    else if k = 7 then
        glyph_flex(b)
    else
        cs_endchar(b)

(* Programs that are refused: an add of one value, random, a roll of more values than there are, a
   copy at one and a half, a dup of a full stack. *)
#define REFUSED_GLYPHS 6

fun cs_repeat{r:nat} .<r>. (left: int(r), b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = cs_num(b, left)
    in
        cs_repeat(left - 1, b)
    end

fun refused_program(k: int, b: &Buf >> _): void =
    if k = 1 then let
        val () = cs_num(b, 5)
    in
        cs_op2(b, 10)
    end else if k = 2 then
        cs_op2(b, 23)
    else if k = 3 then let
        val () = cs_num(b, 1)
        val () = cs_num(b, 2)
        val () = cs_num(b, 3)
        val () = cs_num(b, 1)
    in
        cs_op2(b, 30)
    end else if k = 4 then let
        val () = cs_num(b, 7)
        val () = cs_fixed(b, 1, 32768)
    in
        cs_op2(b, 29)
    end else if k = 5 then let
        val () = cs_repeat(48, b)
    in
        cs_op2(b, 27)
    end else
        ()

fun refused_glyph(k: int, b: &Buf >> _): void = let
    val () = cs_move(b, 10, 10)
    val () = cs_line(b, 300, 0)
    val () = cs_line(b, 0, 300)
    val () = refused_program(k, b)
in
    cs_endchar(b)
end

(* ---- the font matrices ---- *)

(* The bytes of a real, two half bytes each: 0 .. 9 digits, a the point, c a negative exponent, e the
   minus sign, f the end. *)
fun real2(b: &Buf >> _, x: int, y: int): void = let
    val () = put8(b, 30)
    val () = put8(b, x)
in
    put8(b, y)
end

fun real3(b: &Buf >> _, x: int, y: int, z: int): void = let
    val () = real2(b, x, y)
in
    put8(b, z)
end

fun dict_zero(b: &Buf >> _): void = put8(b, 139)

fun matrix_operator(b: &Buf >> _): void = let
    val () = put8(b, 12)
in
    put8(b, 7)
end

datatype FaceMatrix =
      MatrixNone
    | MatrixUsual (* 0.001 0 0 0.001 0 0 *)
    | MatrixSlanted (* 0.001 0.00005 0.0002 0.0008 0.01 -0.02 *)
    | MatrixUnit (* 1 0 0 1 0 0 *)
    | MatrixHalved (* 0.5 -0.1 0.125 0.75 3 -4.5 *)
    | MatrixFine (* 1/2048 0 0 1/2048 0 0 *)
    | MatrixTurned (* 0 0.001 -0.001 0 0 0 *)
    | MatrixCoarse (* 40000 0 0 40000 0 0 *)
    | MatrixUnusable (* 0 0.001 0.001 0.00000001 0 0 *)

fun real_2048th(b: &Buf >> _): void = let
    val () = real3(b, 10, 0, 4)
    val () = put8(b, 136)
    val () = put8(b, 40)
in
    put16(b, 4703)
end

fun matrix_words(m: FaceMatrix, b: &Buf >> _): void =
    case+ m of
    | MatrixNone() => ()
    | MatrixUsual() => let
            val () = real3(b, 10, 0, 31)
            val () = dict_zero(b)
            val () = dict_zero(b)
            val () = real2(b, 28, 63)
            val () = dict_zero(b)
            val () = dict_zero(b)
        in
            matrix_operator(b)
        end
    | MatrixSlanted() => let
            val () = real3(b, 160, 1, 255)
            val () = real2(b, 92, 95)
            val () = real3(b, 160, 0, 47)
            val () = real2(b, 140, 79)
            val () = real2(b, 160, 31)
            val () = real3(b, 234, 2, 255)
        in
            matrix_operator(b)
        end
    | MatrixUnit() => let
            val () = put8(b, 140)
            val () = dict_zero(b)
            val () = dict_zero(b)
            val () = put8(b, 140)
            val () = dict_zero(b)
            val () = dict_zero(b)
        in
            matrix_operator(b)
        end
    | MatrixHalved() => let
            val () = real2(b, 10, 95)
            val () = real2(b, 234, 31)
            val () = real3(b, 161, 37, 255)
            val () = real2(b, 167, 95)
            val () = put8(b, 142)
            val () = real3(b, 228, 165, 255)
        in
            matrix_operator(b)
        end
    | MatrixFine() => let
            val () = real_2048th(b)
            val () = dict_zero(b)
            val () = dict_zero(b)
            val () = real_2048th(b)
            val () = dict_zero(b)
            val () = dict_zero(b)
        in
            matrix_operator(b)
        end
    | MatrixTurned() => let
            val () = dict_zero(b)
            val () = real2(b, 28, 63)
            val () = real3(b, 225, 195, 255)
            val () = dict_zero(b)
            val () = dict_zero(b)
            val () = dict_zero(b)
        in
            matrix_operator(b)
        end
    | MatrixCoarse() => let
            val () = dict_int(b, 40000)
            val () = dict_zero(b)
            val () = dict_zero(b)
            val () = dict_int(b, 40000)
            val () = dict_zero(b)
            val () = dict_zero(b)
        in
            matrix_operator(b)
        end
    | MatrixUnusable() => let
            val () = dict_zero(b)
            val () = real2(b, 28, 63)
            val () = real2(b, 28, 63)
            val () = real2(b, 28, 143)
            val () = dict_zero(b)
            val () = dict_zero(b)
        in
            matrix_operator(b)
        end

(* ---- the faces ---- *)

(* Item k of a series: the glyphs, or the two font dictionaries of a CID face, usual and halved or
   fine by the parity of k. *)
datatype CffItems =
    | ParityGlyphs
    | RefusedGlyphs
    | FontDicts
    | FontDictsAlone

fun item_bytes(kind: CffItems, n: int, k: int, b: &Buf >> _): void =
    case+ kind of
    | ParityGlyphs() => parity_glyph(k % PARITY_GLYPHS, b)
    | RefusedGlyphs() => refused_glyph(k, b)
    | FontDicts() =>
        if k = 0 then
            matrix_words(MatrixUnit(), b)
        else if k = 1 then
            matrix_words(MatrixHalved(), b)
        else
            matrix_words(MatrixNone(), b)
    | FontDictsAlone() =>
        if k = 0 then
            matrix_words(MatrixUsual(), b)
        else if k = 1 then
            matrix_words(MatrixFine(), b)
        else
            matrix_words(MatrixSlanted(), b)

#include "font/raster/synthetic_cff_index.hats"

fun cff_with_top(top: Buf): Buf = let
    var c: Buf = buf_make(256)
    val () = cff_head_and_name(c)
    val () = top_index_head(c, buf_len(top))
    val () = append_owned(c, top)
    val () = put16(c, 0)
    val () = put16(c, 0)
in
    c
end

(* Where the tables behind a top dictionary of d bytes start: header, name INDEX, the dictionary's
   INDEX and two empty ones. *)
fun behind_top(d: int): int = 4 + 6 + 5 + d + 4

fun named_top(m: FaceMatrix, charstrings: int): Buf = let
    var d: Buf = buf_make(64)
    val () = matrix_words(m, d)
    val () = dict_int(d, charstrings)
    val () = put8(d, 17)
in
    d
end

fun dict_bytes(d: Buf): int = let
    val n = buf_len(d)
    val () = buf_free(d)
in
    n
end

(* A name-keyed face of the glyphs of a series. *)
fun parity_named{g:nat}(m: FaceMatrix, series: CffItems, glyphs: int(g)): Buf = let
    val size = dict_bytes(named_top(m, 0))
    var c: Buf = cff_with_top(named_top(m, behind_top(size)))
    val () = append_owned(c, index_buf(series, glyphs, glyphs))
in
    sfnt_wrap(glyphs, c)
end

(* ROS first, as FreeType asks of a CID face. *)
fun keyed_top(m: FaceMatrix, charstrings: int, fdselect: int, fdarray: int): Buf = let
    var d: Buf = buf_make(64)
    val () = dict_zero(d)
    val () = dict_zero(d)
    val () = dict_zero(d)
    val () = put8(d, 12)
    val () = put8(d, 30)
    val () = matrix_words(m, d)
    val () = dict_int(d, charstrings)
    val () = put8(d, 17)
    val () = dict_int(d, fdarray)
    val () = put8(d, 12)
    val () = put8(d, 36)
    val () = dict_int(d, fdselect)
    val () = put8(d, 12)
    val () = put8(d, 37)
in
    d
end

#define KEYED_GLYPHS 24
#define KEYED_DICTS 3

fun fdselect_eights{r:nat} .<r>. (left: int(r), k: int, b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = put8(b, k / PARITY_GLYPHS)
    in
        fdselect_eights(left - 1, k + 1, b)
    end

(* A CID-keyed face: the glyphs three times over, each time under another font dictionary. *)
fun parity_keyed(m: FaceMatrix, dicts: CffItems): Buf = let
    val cs = index_buf(ParityGlyphs(), KEYED_GLYPHS, KEYED_GLYPHS)
    val cs_at = behind_top(dict_bytes(keyed_top(m, 0, 0, 0)))
    val fds_at = cs_at + buf_len(cs)
    val fda_at = fds_at + 1 + KEYED_GLYPHS
    var c: Buf = cff_with_top(keyed_top(m, cs_at, fds_at, fda_at))
    val () = append_owned(c, cs)
    val () = put8(c, 0)
    val () = fdselect_eights(KEYED_GLYPHS, 0, c)
    val () = append_owned(c, index_buf(dicts, KEYED_DICTS, KEYED_DICTS))
in
    sfnt_wrap(KEYED_GLYPHS, c)
end
