#include "font/native/text/native_pipeline_test.hats"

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
    val n = strlen_sz(text)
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
