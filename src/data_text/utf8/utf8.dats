#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

fn decode_counted{l,n:nat | l <= UTF8_DECODE_LIMIT; n <= SCALAR_TEXT_LIMIT}(
    source: !Buf,
    length: int(l),
    count: int(n),
    errors: [e:nat] int(e)
):<1> DecodeResult = let
    val text = scalar_text_make(count, errors)
in
    if utf8_store(source, length, text) then
        DecodedText(text)
    else let
        val () = scalar_dispose(text)
    in
        InvalidTextSpan()
    end
end

fn decode_owned{l:nat | l <= UTF8_DECODE_LIMIT}(
    source: !Buf,
    length: int(l),
    m: Utf8MeasureOf(l)
):<1> DecodeResult =
    if m.count > SCALAR_TEXT_MAX_COUNT then
        InvalidTextSpan()
    else
        decode_counted(source, length, m.count, m.errors)

(* The module's one length gate: the two comparisons below and the count's are the whole check. *)
implement text_decode(source, length) =
    if length > buf_len(source) then
        InvalidTextSpan()
    else if length > UTF8_DECODE_MAX_BYTES then
        InvalidTextSpan()
    else
        decode_owned(source, length, utf8_measure(source, length))
