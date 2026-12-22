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

(* The one place a raw text length from outside is parsed, once as a 32-bit int (negative is refused); the
   font_draw and font_width faces use it. *)
implement font_text_raw_length(n) = let
    val k = int_of_llint(llint_of_any_int(n))
in
    if k >= 0 then
        @{usable = true, size = k}
    else
        @{usable = false, size = 0}
end

fn slice_copy{m,s,l:nat | s + l <= m}(
    b: !BufN(m),
    start: int(s),
    length: int(l)
):<1> FontTextSource = let
    var source = buf_make(length)
    val () = buf_append_range(source, b, start, length)
in
    FontTextSourceReady(source)
end

fn slice_source{m,s,l:nat}(b: !BufN(m), start: int(s), length: int(l)):<1> FontTextSource = let
    val held = bufn_capacity(b)
in
    if start > held then
        FontTextSourceRejected()
    else if length > held - start then
        FontTextSourceRejected()
    else
        slice_copy(b, start, length)
end

implement font_text_slice_source(b, start, length) = let
    val () = buf_index_borrow(b)
    val result = slice_source(b, start, length)
    val () = buf_unindex_borrow(b)
in
    result
end
