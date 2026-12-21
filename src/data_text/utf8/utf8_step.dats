#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

(* The byte at offset + relative of a window of a bytes below the limit, or 0 past the window
   (never decoded). The position o + r (r < a) is written as l - ((l - o) - r): each difference
   is of naturals, so it fits an int with no upper bound on the limit. *)
fn byte_at{l,o,a,r:nat | o + a <= l; r < 4}(
    source: !Buf,
    limit: int(l),
    offset: int(o),
    size: int(a),
    relative: int(r)
):<1> Utf8Byte =
    if relative < size then
        buf_peek(source, limit - ((limit - offset) - relative))
    else
        0 (* beyond the limit: not part of the window *)

implement utf8_advance(source, limit, offset) = let
    val [a:int] size = utf8_window_size(limit, offset)
    val window: Utf8WindowOf(a) = @{
        available = size,
        first = byte_at(source, limit, offset, size, 0),
        second = byte_at(source, limit, offset, size, 1),
        third = byte_at(source, limit, offset, size, 2),
        fourth = byte_at(source, limit, offset, size, 3)
    }
in
    utf8_window_advance(window, limit, offset)
end

fn ended{o:int}(offset: int(o)):<> Utf8Step(o) = @{kind = Utf8End(), value = 0, next = offset}

implement utf8_step{l,o}(source, limit, offset) =
    if limit > buf_len(source) then
        ended(offset)
    else if limit < 0 then
        ended(offset)
    else if offset < 0 then
        ended(offset)
    else if offset >= limit then
        ended(offset)
    else
        utf8_step_of{o}{l}(utf8_advance(source, limit, offset), offset)
