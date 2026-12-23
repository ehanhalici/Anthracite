#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_bytes.hats"
staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "font/resources/font_fixture.sats"
#include "./../../support/test_fill.hats"

(* Fixture bytes are stored through a 2-byte indexed scratch owner and the total
   buf_copy_range; a write outside the buffer is a broken fixture and stops loudly. *)
(* The two bytes of s stored at a when they fit the capacity of b; otherwise nothing. *)
fun store_word{n:nat}{a:int}(b: !BufN(n), a: int(a), s: !BufN(2)): void =
    if a >= 0 then (
        if a + 2 <= bufn_capacity(b) then
            bufn_copy(b, a, s, 0, 2)
        else
            ()
    ) else
        ()

implement fixture_put16(b, p, v) = let
    val s = bufn_make(2)
    val () = bufn_set(s, 0, test_byte((v / 256) % 256))
    val () = bufn_set(s, 1, test_byte(v % 256))
    val () = bufn_set_len(s, 2)
    val at = airlock_int(p)
    val () = buf_index_borrow(b)
    val () = store_word(b, at, s)
    val () = buf_unindex_borrow(b)
    val sb = buf_index_close(s)
    val used = buf_len(b)
    val () = test_fill(b) (* the copy is capacity-checked: compare over the whole capacity *)
    val stored = buf_range_eq(b, at, sb, 0, 2)
    val restored = buf_set_len_checked(b, used)
    val () = buf_free(sb)
in
    if stored andalso restored then
        ()
    else
        anth_die_void()
end

implement fixture_put32(b, p, v) = let
    val () = fixture_put16(b, p, v / WORD16_MODULUS)
in
    fixture_put16(b, p + 2, v % WORD16_MODULUS)
end

fun directory_record(b: !Buf, i: int, table: SfntTable, at: int, bytes: int): void = let
    val p = (12 + (i * 16))
    val () = fixture_put32(b, p, sfnt_table_code(table))
    val () = fixture_put32(b, p + 8, at)
in
    fixture_put32(b, p + 12, bytes)
end

fun fixture_directory(b: !Buf): void = let
    val () = fixture_put32(b, 0, WORD16_MODULUS)
    val () = fixture_put16(b, 4, 7)
    val () = directory_record(b, 0, TableCmap(), 124, 64)
    val () = directory_record(b, 1, TableGlyf(), 188, 0)
    val () = directory_record(b, 2, TableHead(), 188, 54)
    val () = directory_record(b, 3, TableHhea(), 244, 36)
    val () = directory_record(b, 4, TableHmtx(), 280, 10)
    val () = directory_record(b, 5, TableLoca(), 292, 8)
in
    directory_record(b, 6, TableMaxp(), 300, 32)
end

fun fixture_metrics(b: !Buf): void = let
    val () = fixture_put32(b, 188, WORD16_MODULUS)
    val () = fixture_put32(b, 200, 1594834165)
    val () = fixture_put16(b, 206, 1000)
    val () = fixture_put32(b, 244, WORD16_MODULUS)
    val () = fixture_put16(b, 248, 800)
    val () = fixture_put16(b, 250, 65336)
    val () = fixture_put16(b, 278, 2)
    val () = fixture_put16(b, 280, 500)
    val () = fixture_put16(b, 286, 65516)
    val () = fixture_put16(b, 288, 30)
    val () = fixture_put32(b, 300, WORD16_MODULUS)
in
    fixture_put16(b, 304, 3)
end

fun fixture_cmap_header(b: !Buf, encoding: int): void = let
    val () = fixture_put16(b, 126, 1)
    val () = fixture_put16(b, 128, 3)
    val () = fixture_put16(b, 130, encoding)
in
    fixture_put32(b, 132, 12)
end

fun fixture_cmap4(b: !Buf): void = let
    val () = fixture_cmap_header(b, 1)
    val () = fixture_put16(b, 136, 4)
    val () = fixture_put16(b, 138, 32)
    val () = fixture_put16(b, 142, 4)
    val () = fixture_put16(b, 150, 65)
    val () = fixture_put16(b, 152, WORD16_MAX_VALUE)
    val () = fixture_put16(b, 156, 65)
    val () = fixture_put16(b, 158, WORD16_MAX_VALUE)
    val () = fixture_put16(b, 160, 65472)
in
    fixture_put16(b, 162, 1)
end

fun fixture_cmap12(b: !Buf): void = let
    val () = fixture_cmap_header(b, 10)
    val () = fixture_put16(b, 136, 12)
    val () = fixture_put32(b, 140, 40)
    val () = fixture_put32(b, 148, 2)
    val () = fixture_put32(b, 152, 65)
    val () = fixture_put32(b, 156, 65)
    val () = fixture_put32(b, 160, 1)
    val () = fixture_put32(b, 164, 128512)
    val () = fixture_put32(b, 168, 128512)
in
    fixture_put32(b, 172, 2)
end

implement fixture_font(map) = let
    var b: Buf = buf_make(352)
    val () = fixture_directory(b)
    val () = fixture_metrics(b)
    val () =
        case+ map of
        | Fixture4() => fixture_cmap4(b)
        | Fixture12() => fixture_cmap12(b)
    val () = buf_extend(b, 332)
in
    b
end

fun composite_outline(b: !Buf): void = let
    val () = fixture_put16(b, 332, WORD16_MAX_VALUE)
    val () = fixture_put16(b, 342, 35)
    val () = fixture_put16(b, 344, 2)
    val () = fixture_put16(b, 350, 1)
    val () = fixture_put16(b, 352, 2)
in
    fixture_put16(b, 354, 2)
end

fun simple_outline(b: !Buf): void = let
    val () = fixture_put16(b, 358, 1)
    val () = fixture_put16(b, 364, 100)
    val () = fixture_put16(b, 366, 100)
    val () = fixture_put16(b, 368, 3)
    val () = fixture_put32(b, 372, 16843009) (* four flag bytes of 1 *)
    val () = fixture_put16(b, 378, 100)
    val () = fixture_put16(b, 382, 65436)
in
    fixture_put16(b, 388, 100)
end

implement fixture_outline_font() = let
    var b = fixture_font(Fixture4())
    val () = buf_extend(b, 392)
    val () = fixture_put32(b, 36, 332)
    val () = fixture_put32(b, 40, 60)
    val () = fixture_put16(b, 296, 13)
    val () = fixture_put16(b, 298, 30)
    val () = composite_outline(b)
    val () = simple_outline(b)
in
    b
end
