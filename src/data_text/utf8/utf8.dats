#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"
#include "data_text/private/buf_slot.hats"
#include "foundation/nat_ix.hats"

fun decode_owned{l:nat}(source: !Buf, length: int(l), m: Utf8Measure): DecodeResult = let
    val count = m.count
    val [a:int] values = alloc(4 * count)
    val [b:int] starts = alloc(4 * count)
    val [c:int] ends = alloc(4 * count)
    val stored = utf8_store(source, length, values, starts, ends, count)
in
    if stored then
        DecodedText(ScalarText(values, starts, ends, count, m.errors))
    else let
        val () = bufn_free(values)
        and () = bufn_free(starts)
        and () = bufn_free(ends)
    in
        InvalidTextSpan()
    end
end

implement text_decode(source, length) =
    if ilt(length, 0) orelse igt(length, buf_len(source)) orelse igt(length, UTF8_DECODE_MAX_BYTES)
    then
        InvalidTextSpan()
    else
        case+ nat_ix(length) of
        | ~Some_vt(l) => decode_owned(source, l, utf8_measure(source, l))
        | ~None_vt() => InvalidTextSpan()
