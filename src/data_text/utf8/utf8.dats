#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"
#include "data_text/private/buf_slot.hats"

fn decode_owned{l:nat | l <= UTF8_DECODE_LIMIT}(
    source: !Buf,
    length: int(l),
    m: Utf8MeasureOf(l)
):<1> DecodeResult = let
    val count = m.count
    val [a:int] values = alloc(4 * count)
    val [b:int] starts = alloc(4 * count)
    val [c:int] ends = alloc(4 * count)
    val stored = utf8_store(source, length, values, starts, ends, count)
in
    if stored then
        DecodedText(scalar_text_of(values, starts, ends, count, m.errors))
    else let
        val () = bufn_free(values)
        and () = bufn_free(starts)
        and () = bufn_free(ends)
    in
        InvalidTextSpan()
    end
end

(* The module's one length gate: the plain length is lifted once and every bound below is the
   comparison that follows (airlock_int states nothing). *)
implement text_decode(source, length) = let
    val l = airlock_int(length)
in
    if l < 0 then
        InvalidTextSpan()
    else if l > buf_len(source) then
        InvalidTextSpan()
    else if l > UTF8_DECODE_MAX_BYTES then
        InvalidTextSpan()
    else
        decode_owned(source, l, utf8_measure(source, l))
end
