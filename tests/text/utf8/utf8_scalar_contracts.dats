#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "text/utf8/utf8_contracts.sats"

fun extend_checked(b: &Buf >> Buf, size: int): void = let
    val n = airlock_int(size)
in
    if n >= 0 then
        buf_extend(b, n)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_size")
    in
        anth_die_void()
    end
end

fun scalar(b: &Buf >> _, cp: int): Nat = let
    val count = utf8_test_write(b, cp)
    val step = utf8_step(b, count, 0)
in
    case+ step.kind of
    | Utf8End() => 1
    | Utf8Malformed() => 1
    | Utf8Scalar() => test_miss(ieq(step.value, cp) andalso ieq(step.next, count))
end

fun scalars{n:nat} .<n>. (n: int(n), b: &Buf >> _, cp: int, total: Nat): Nat =
    if n = 0 then
        total
    else let
        val error = (
            if ige(cp, UNICODE_SURROGATE_START) andalso ile(cp, 57343) then
                0
            else
                scalar(b, cp)
        ): Nat
    in
        scalars(n - 1, b, (cp + 1), total + error)
    end

fun first_bytes{n:nat} .<n>. (n: int(n), b: &Buf >> _, byte: int, total: Nat): Nat =
    if n = 0 then
        total
    else let
        val () = buf_index_var(b)
        val written = (
            if bufn_capacity(b) >= 1 then
                (bufn_set(b, 0, byte); 1)
            else
                0
        ): [w:nat | w <= 1] int(w)
        val () = buf_unindex_var(b)
        val () = extend_checked(b, written)
        val step = utf8_step(b, written, 0)
        val error = (
            case+ step.kind of
            | Utf8End() => 1
            | Utf8Scalar() =>
                test_miss(ilt(byte, 128) andalso ieq(step.value, byte) andalso ieq(step.next, 1))
            | Utf8Malformed() => test_miss(ige(byte, 128) andalso ieq(step.next, 1))
        ): Nat
    in
        first_bytes(n - 1, b, (byte + 1), total + error)
    end

implement utf8_test_scalars() = let
    var b: Buf = buf_make(4)
    val errors: Nat = scalars(1114112, b, 0, 0) + first_bytes(256, b, 0, 0)
    val () = buf_free(b)
in
    errors
end
