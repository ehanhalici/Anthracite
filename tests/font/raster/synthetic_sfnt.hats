(* Synthetic font files built byte by byte for the raster tests: the big-endian writers, a table
   directory record and the fixed tables both kinds of face share (cmap, head, hhea, hmtx, in
   this order and 204 bytes in all); maxp and the outline tables come after them. *)
#define SFNT_CMAP_IN 0
#define SFNT_HEAD_IN 48
#define SFNT_HHEA_IN 104
#define SFNT_HMTX_IN 140
#define SFNT_HMTX_BYTES 64
#define SFNT_FIXED_BYTES 204

fun put8(b: &Buf >> _, v: int): void = buf_push(b, test_byte(v))

fun put16(b: &Buf >> _, v: int): void = let
    val u: int = if v < 0 then v + 65536 else v
    val () = buf_push(b, test_byte(g0int_div(u, 256)))
in
    buf_push(b, test_byte(g0int_mod(u, 256)))
end

fun put32(b: &Buf >> _, v: int): void = let
    val () = put16(b, v / 65536)
in
    put16(b, v % 65536)
end

fun put_zeros{r:nat} .<r>. (left: int(r), b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = put8(b, 0)
    in
        put_zeros(left - 1, b)
    end

fun append_owned(dst: &Buf >> _, src: Buf): void = let
    val () = buf_index_borrow(src)
    val () = buf_append_whole(dst, src)
    val () = buf_unindex_borrow(src)
in
    buf_free(src)
end

fun table_record(b: &Buf >> _, tag: int, at: int, bytes: int): void = let
    val () = put32(b, tag)
    val () = put32(b, 0)
    val () = put32(b, at)
in
    put32(b, bytes)
end

(* cmap format 4 mapping 'A' to glyph 1 (48 bytes). *)
fun sfnt_cmap(b: &Buf >> _): void = let
    val () = put16(b, 0)
    val () = put16(b, 1)
    val () = put16(b, 3)
    val () = put16(b, 1)
    val () = put32(b, 12)
    val () = put16(b, 4)
    val () = put16(b, 32)
    val () = put16(b, 0)
    val () = put16(b, 4)
    val () = put_zeros(6, b)
    val () = put16(b, 65)
    val () = put16(b, 65535)
    val () = put16(b, 0)
    val () = put16(b, 65)
    val () = put16(b, 65535)
    val () = put16(b, 65472)
    val () = put16(b, 1)
in
    put_zeros(8, b)
end

(* head (54 bytes, padded to 56), hhea (36), hmtx (one long metric and the bearings
   of 30 more glyphs, 64). *)
fun sfnt_metrics_tables(b: &Buf >> _): void = let
    val () = put_zeros(12, b)
    val () = put32(b, 1594834165)
    val () = put16(b, 0)
    val () = put16(b, 1000)
    val () = put_zeros(36, b)
    val () = put32(b, WORD16_MODULUS)
    val () = put16(b, 800)
    val () = put16(b, ~200)
    val () = put_zeros(24, b)
    val () = put16(b, 0)
    val () = put16(b, 1)
    val () = put16(b, 500)
in
    put_zeros(62, b)
end
