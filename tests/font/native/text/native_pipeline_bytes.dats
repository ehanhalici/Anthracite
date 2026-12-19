#include "font/native/text/native_pipeline_test.hats"
staload "foundation/arith.sats"

fun copy{c,n,i:nat} .<n>. (left: int(n), text: string, b: !BufN(c), index: int(i)): void =
    if left = 0 then
        ()
    else if index < bufn_capacity(b) then let
        val () = bufn_set(b, index, c_str_byte(text, index))
    in
        copy(left - 1, text, b, index + 1)
    end else
        ()

implement pipeline_bytes(text) = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n =
        (let
            val k = strlen_of(text)
        in
            if strlen_fits(k) then k else 0
        end): Sz
    val bn = bufn_make(max(n, 1))
in
    let
        val () = copy(n, text, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end
