#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

fun available{l,o:nat | o < l}(
    limit: int(l),
    offset: int(o)
): [a:int | 1 <= a; a <= 4; o + a <= l] int(a) = if limit - offset >= 4 then 4 else limit - offset

(* A byte past the limit is not part of the window: available caps the readable count, so the filler 0 is never decoded. *)
fun byte_at{l,o:nat | o < l}(source: !Buf, limit: int(l), offset: int(o), relative: int): int =
    if ilt(relative, limit - offset) then
        buf_peek(source, iadd(offset, relative))
    else
        0 (* beyond the limit: not part of the window *)

implement utf8_advance(source, limit, offset) = let
    val [a:int] size = available(limit, offset)
    val window: Utf8WindowOf(a) = @{
        available = size,
        first = byte_at(source, limit, offset, 0),
        second = byte_at(source, limit, offset, 1),
        third = byte_at(source, limit, offset, 2),
        fourth = byte_at(source, limit, offset, 3)
    }
in
    utf8_window_advance(window, offset)
end

fun bounded{l:nat}(source: !Buf, limit: int(l), offset: int): Utf8Step = let
    val [i:int] o = airlock_int(offset)
in
    if o < 0 then
        @{kind = Utf8End(), value = 0, next = offset}
    else if o >= limit then
        @{kind = Utf8End(), value = 0, next = offset}
    else let
        val step = utf8_advance(source, limit, o)
    in
        utf8_step_of{i}{l}(step, o)
    end
end

(* A limit from outside the module enters indexed code once, by the test below (no boxed Option on this flat path); a negative limit ends the walk. *)
implement utf8_step(source, limit, offset) = let
    val [l:int] n = airlock_int(limit)
in
    if igt(limit, buf_len(source)) then
        @{kind = Utf8End(), value = 0, next = offset}
    else if n >= 0 then
        bounded{l}(source, n, offset)
    else
        @{kind = Utf8End(), value = 0, next = offset}
end
