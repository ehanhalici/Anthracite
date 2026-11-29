fun push_png_loop{i:nat | i <= 69} .<69-i>. (b: &Buf >> _, i: int(i)): void =
    if i >= 69 then
        ()
    else let
        val () = buf_push(b, png_byte(i))
    in
        push_png_loop(b, i + 1)
    end

fun push_png(b: &Buf >> _): void = push_png_loop(b, 0)

implement make_png() = let
    var pb = buf_make(80)
    val () = push_png(pb)
in
    pb
end
