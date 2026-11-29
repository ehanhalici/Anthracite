#include "data_font/private/font_text_internal.hats"
staload "data_font/text/private/font_text_dispatch.sats"

(* Invariant: the C boundary passes the pointer and byte length of a readable text; the length is checked
   here, and the decoder rejects a text past its own capacity bound. *)
implement font_text_source_rejected() = let
    val () = println!("event=font_text status=failed reason=invalid_source")
in
    0
end

fun raw_copy{n:nat}(p: ptr, length: int(n)): FontTextSource = let
    var source = buf_make(length)
    val () = buf_append(source, p, length)
in
    FontTextSourceReady(source)
end

implement font_text_raw_source(p, length) = let
    val n = airlock_int(length)
in
    if n >= 0 then
        raw_copy(p, n)
    else
        FontTextSourceRejected()
end

fun slice_copy(b: !Buf, start: int, length: int): FontTextSource = let
    var source = buf_make(length)
    val () = buf_append_at(source, b, start, length)
in
    FontTextSourceReady(source)
end

fun slice_bounded(b: !Buf, start: int, length: int): FontTextSource = let
    val remaining = isub(buf_cap(b), start)
in
    if ilt(length, 0) orelse igt(length, remaining) then
        FontTextSourceRejected()
    else
        slice_copy(b, start, length)
end

implement font_text_slice_source(b, start, length) =
    if ilt(start, 0) orelse igt(start, buf_cap(b)) then
        FontTextSourceRejected()
    else
        slice_bounded(b, start, length)
