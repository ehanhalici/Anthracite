(* A synthetic CFF face: the words of its charstrings and dictionaries, and the SFNT file around the
   table. *)
(* Where the fixed tables start: behind the directory of six tables; maxp 0.5 (6 bytes,
   padded to 8) and the CFF table follow them. *)
#define SFNT_TABLES_AT 108
#define SFNT_CFF_AT 320

(* ---- Type 2 charstring words ---- *)
fun cs_num(b: &Buf >> _, v: int): void = let
    val () = put8(b, 28)
in
    put16(b, v)
end

fun cs_line(b: &Buf >> _, dx: int, dy: int): void = let
    val () = cs_num(b, dx)
    val () = cs_num(b, dy)
in
    put8(b, 5)
end

fun cs_move(b: &Buf >> _, dx: int, dy: int): void = let
    val () = cs_num(b, dx)
    val () = cs_num(b, dy)
in
    put8(b, 21)
end

fun cs_callsubr(b: &Buf >> _, operand: int): void = let
    val () = cs_num(b, operand)
in
    put8(b, 10)
end

fun cs_callgsubr(b: &Buf >> _, operand: int): void = let
    val () = cs_num(b, operand)
in
    put8(b, 29)
end

fun cs_return(b: &Buf >> _): void = put8(b, 11)

fun cs_endchar(b: &Buf >> _): void = put8(b, 14)

fun dict_int(b: &Buf >> _, v: int): void = let
    val () = put8(b, 29)
in
    put32(b, v)
end

fun sfnt_wrap(glyphs: int, cff: Buf): Buf = let
    var b: Buf = buf_make(512)
    val () = put32(b, 1330926671) (* OTTO *)
    val () = put16(b, 6)
    val () = put16(b, 64)
    val () = put16(b, 2)
    val () = put16(b, 32)
    val () = table_record(b, 1128678944, SFNT_CFF_AT, buf_len(cff)) (* CFF  *)
    val () = table_record(b, 1668112752, SFNT_TABLES_AT + SFNT_CMAP_IN, 48) (* cmap *)
    val () = table_record(b, 1751474532, SFNT_TABLES_AT + SFNT_HEAD_IN, 54) (* head *)
    val () = table_record(b, 1751672161, SFNT_TABLES_AT + SFNT_HHEA_IN, 36) (* hhea *)
    val () = table_record(b, 1752003704, SFNT_TABLES_AT + SFNT_HMTX_IN, SFNT_HMTX_BYTES) (* hmtx *)
    val () = table_record(b, 1835104368, SFNT_TABLES_AT + SFNT_FIXED_BYTES, 6) (* maxp *)
    val () = sfnt_cmap(b)
    val () = sfnt_metrics_tables(b)
    val () = put32(b, 20480)
    val () = put16(b, glyphs)
    val () = put16(b, 0)
    val () = append_owned(b, cff)
in
    b
end
