#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "foundation/work_tally.sats"
staload "data_font/text/private/font_text_dispatch.sats"

(* Invariant: the C boundary passes the pointer and byte length of a readable text; the length is checked
   here, and the decoder rejects a text past its own capacity bound. *)
implement font_text_source_rejected(f) = let
    val () = font_report(f, ReportFont(ReportTextSource()))
in
    0
end

(* The one place the length font_draw_at is asked for is parsed: a negative one is refused. *)
implement font_text_raw_length(n) =
    if n >= 0 then
        @{usable = true, size = n}
    else
        @{usable = false, size = 0}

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
