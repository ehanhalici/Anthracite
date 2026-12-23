#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "text/utf8/utf8_contracts.sats"
#include "./../../support/test_scalar_text.hats"
#include "./../../support/test_fill.hats"

fun sample(): Buf = let
    val b = bufn_make(15)
    val () = bufn_set(b, 0, 196)
    and () = bufn_set(b, 1, 176)
    val () = bufn_set(b, 2, 204)
    and () = bufn_set(b, 3, 135)
    val () = bufn_set(b, 4, 216)
    and () = bufn_set(b, 5, 168)
    val () = bufn_set(b, 6, 217)
    and () = bufn_set(b, 7, 142)
    val () = bufn_set(b, 8, 240)
    and () = bufn_set(b, 9, 159)
    val () = bufn_set(b, 10, 152)
    and () = bufn_set(b, 11, 128)
    val () = bufn_set(b, 13, 226)
    and () = bufn_set(b, 14, 130)
in
    let
        val raw = buf_index_close(b)
        val () = test_fill(raw)
    in
        raw
    end
end

fun values{n:nat}(t: !ScalarTextOf(n)): bool =
    ieq(scalar_count(t), 7)
        andalso ieq(scalar_errors(t), 1)
        andalso scalar_value_is(t, 0, 304)
        andalso scalar_value_is(t, 1, 775)
        andalso scalar_value_is(t, 2, 1576)
        andalso scalar_value_is(t, 3, 1614)
        andalso scalar_value_is(t, 4, 128512)
        andalso scalar_value_is(t, 5, 0)
        andalso scalar_value_is(t, 6, UNICODE_REPLACEMENT_SCALAR)

fun spans{n:nat}(t: !ScalarTextOf(n)): bool =
    scalar_start_is(t, 0, 0)
        andalso scalar_end_is(t, 0, 2)
        andalso scalar_start_is(t, 3, 6)
        andalso scalar_end_is(t, 3, 8)
        andalso scalar_start_is(t, 4, 8)
        andalso scalar_end_is(t, 4, 12)
        andalso scalar_start_is(t, 5, 12)
        andalso scalar_end_is(t, 5, 13)
        andalso scalar_start_is(t, 6, 13)
        andalso scalar_end_is(t, 6, 15)

fun exact(b: !Buf): Nat = let
    val baseline = mem_live()
in
    case+ text_decode(b, 15) of
    | ~InvalidTextSpan() => 1
    | ~DecodedText(t) => let
            val ok = values(t) andalso spans(t) andalso ieq(mem_live() - baseline, 84)
            val () = scalar_dispose(t)
        in
            if ok andalso ieq(mem_live(), baseline) then
                0
            else
                1
        end
end

fun invalid{l:nat}(b: !Buf, length: int(l)): Nat =
    case+ text_decode(b, length) of
    | ~InvalidTextSpan() => 0
    | ~DecodedText(t) => let
            val () = scalar_dispose(t)
        in
            1
        end

fun ended{l,o:int}(b: !Buf, limit: int(l), offset: int(o)): Nat = let
    val step = utf8_step(b, limit, offset)
in
    case+ step.kind of
    | Utf8End() => 0
    | Utf8Scalar() => 1
    | Utf8Malformed() => 1
end

fun empty(b: !Buf): Nat =
    case+ text_decode(b, 0) of
    | ~InvalidTextSpan() => 1
    | ~DecodedText(t) => let
            val ok = ieq(scalar_count(t), 0) andalso ieq(scalar_errors(t), 0)
            val () = scalar_dispose(t)
        in
            if ok then 0 else 1
        end

implement utf8_test_storage() = let
    val b = sample()
    val errors: Nat =
        exact(b)
            + empty(b)
            + invalid(b, 16)
            + invalid(b, 268435457)
            + ended(b, 15, ~1)
            + ended(b, 15, 15)
            + ended(b, 16, 0)
            + ended(b, ~1, 0)
    val () = buf_free(b)
in
    errors
end
