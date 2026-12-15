(* The bytes of the two image files built in the program (make_png, make_jpg), which the graphics
   self test and the image tests decode: printed in full and compared with the golden. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_image/img_png.sats"
staload "data_image/img_jpg.sats"

fun print_bytes{n,i:nat | i <= n} .<n-i>. (b: !BufN(n), n: int(n), i: int(i)): void =
    if i >= n then
        print_newline()
    else let
        val () = print!(" ", bufn_get(b, i))
    in
        print_bytes(b, n, i + 1)
    end

(* Every byte of the storage (length and capacity are printed beside it). *)
fun print_file(name: string, file: Buf): void = let
    val length = buf_len(file)
    val b = buf_index_open(file)
    val n = bufn_capacity(b)
    val () = print!(name, " bytes=", length, " capacity=", n, " :")
    val () = print_bytes(b, n, 0)
in
    bufn_free(b)
end

implement main0() = let
    val () = print_file("png", make_png())
in
    print_file("jpg", make_jpg())
end
