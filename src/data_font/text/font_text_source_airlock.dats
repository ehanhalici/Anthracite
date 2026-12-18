#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"

(* Invariant: the C boundary passes the pointer and byte length of a readable text; the length is checked
   here, and the decoder rejects a text past its own capacity bound. *)
implement font_text_source_rejected() = let
    val () = println!("event=font_text status=failed reason=invalid_source")
in
    0
end

(* The one place a raw text length from outside is parsed (negative is refused); font_draw, font_width and the raw copy use it. *)
implement font_text_raw_length(n) = let
    val k = airlock_int(n)
in
    if k >= 0 then
        @{usable = true, size = k}
    else
        @{usable = false, size = 0}
end

fun slice_copy{s,l:nat}(b: !Buf, start: int(s), length: int(l)): FontTextSource = let
    var source = buf_make(length)
    val () = buf_append_at(source, b, start, length)
in
    FontTextSourceReady(source)
end

fun slice_bounded{s,l:int | s >= 0}(b: !Buf, start: int(s), length: int(l)): FontTextSource = let
    val remaining = arith_sub(buf_cap(b), start)
in
    if length < 0 then
        FontTextSourceRejected()
    else if length > remaining then
        FontTextSourceRejected()
    else
        slice_copy(b, start, length)
end

(* The raw start and length from outside enter typed code here, once (any int is a 32-bit int). *)
implement font_text_slice_source(b, start, length) = let
    val s = int_of_llint(llint_of_any_int(start))
    val l = int_of_llint(llint_of_any_int(length))
in
    if s < 0 then
        FontTextSourceRejected()
    else if s > buf_cap(b) then
        FontTextSourceRejected()
    else
        slice_bounded(b, s, l)
end
