#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
#include "./../../support/test_bytes.hats"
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
                (bufn_set(b, 0, test_byte(byte)); 1)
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

(* The character boundaries a forward walk takes and the backward step that undoes it. A stray
   continuation byte is one byte in both (it never swallows the byte after it); a lead byte whose
   sequence is cut short ends where its valid bytes end. *)
fun raw3(a: int, b: int, c: int): Buf = let
    var buf: Buf = buf_make(4)
    val () = buf_push(buf, test_byte(a))
    val () = buf_push(buf, test_byte(b))
    val () = buf_push(buf, test_byte(c))
in
    buf
end

fun raw5(a: int, b: int, c: int, d: int, e: int): Buf = let
    var buf: Buf = buf_make(8)
    val () = buf_push(buf, test_byte(a))
    val () = buf_push(buf, test_byte(b))
    val () = buf_push(buf, test_byte(c))
    val () = buf_push(buf, test_byte(d))
    val () = buf_push(buf, test_byte(e))
in
    buf
end

fun next_at(b: !Buf, position: int): int = let
    val n = buf_len(b)
    val at = airlock_int(position)
in
    if at < 0 then
        at
    else if at >= n then
        at
    else let
        val step = utf8_step(b, n, at)
    in
        step.next
    end
end

fun back_at(b: !Buf, position: int): int = let
    val n = buf_len(b)
    val at = airlock_int(position)
in
    if at < 0 then
        at
    else if at > n then
        at
    else
        utf8_back(b, at)
end

fun stray_cases(): Nat = let
    (* A 0x80 0x42: the stray continuation is one byte; it does not swallow the 0x42. *)
    var stray = raw3(0x41, 0x80, 0x42)
    (* 0xE2 0x41 0x42: a lead cut short by an ASCII byte is one byte. *)
    var cut = raw3(0xE2, 0x41, 0x42)
    (* 0xE2 0x82 0xAC: one scalar. *)
    var euro = raw3(0xE2, 0x82, 0xAC)
    (* 0xF0 0x9F 0x98 0x80 then a stray 0x80: the scalar, then one stray byte. *)
    var smile = raw5(0xF0, 0x9F, 0x98, 0x80, 0x80)
    (* Five stray continuation bytes: one byte each, both ways. *)
    var strays = raw5(0x80, 0x80, 0x80, 0x80, 0x80)
    val errors: Nat =
        (test_miss(ieq(next_at(stray, 1), 2))
            + test_miss(ieq(next_at(stray, 0), 1))
            + test_miss(ieq(back_at(stray, 3), 2))
            + test_miss(ieq(back_at(stray, 2), 1))
            + test_miss(ieq(back_at(stray, 1), 0))
            + test_miss(ieq(next_at(cut, 0), 1))
            + test_miss(ieq(next_at(euro, 0), 3))
            + test_miss(ieq(back_at(euro, 3), 0))
            + test_miss(ieq(next_at(smile, 0), 4))
            + test_miss(ieq(next_at(smile, 4), 5))
            + test_miss(ieq(back_at(smile, 5), 4))
            + test_miss(ieq(back_at(smile, 4), 0))
            + test_miss(ieq(next_at(strays, 0), 1))
            + test_miss(ieq(back_at(strays, 5), 4))
            + test_miss(ieq(back_at(strays, 1), 0))
            + test_miss(ieq(back_at(strays, 0), 0)))
    val () = buf_free(stray)
    val () = buf_free(cut)
    val () = buf_free(euro)
    val () = buf_free(smile)
    val () = buf_free(strays)
in
    errors
end

(* The bytes the random buffers draw from: ASCII, continuation bytes, every lead class and the
   bytes that bound the second-byte rules. *)
fun pick(i: int): int =
    if ieq(i, 0) then
        0x41
    else if ieq(i, 1) then
        0x80
    else if ieq(i, 2) then
        0xBF
    else if ieq(i, 3) then
        0xC2
    else if ieq(i, 4) then
        0xE0
    else if ieq(i, 5) then
        0xE2
    else if ieq(i, 6) then
        0xED
    else if ieq(i, 7) then
        0xF0
    else if ieq(i, 8) then
        0xF4
    else if ieq(i, 9) then
        0xFF
    else if ieq(i, 10) then
        0xA0
    else if ieq(i, 11) then
        0x90
    else if ieq(i, 12) then
        0x8F
    else if ieq(i, 13) then
        0x9F
    else if ieq(i, 14) then
        0x82
    else
        0xAC

fun draw{n:nat} .<n>. (n: int(n), b: &Buf >> _, seed: int): int =
    if n = 0 then
        seed
    else let
        val next = (seed * 75 + 74) % 65537
        val () = buf_push(b, test_byte(pick(next % 16)))
    in
        draw(n - 1, b, next)
    end

(* Walking forward from 0 takes the boundaries; at each one the backward step returns the
   boundary before it. *)
fun chain{l,o:nat | o <= l} .<l-o>. (b: !Buf, l: int(l), o: int(o), errors: Nat): Nat =
    if o >= l then
        errors
    else let
        val step = utf8_advance(b, l, o)
        val miss = test_miss(ieq(utf8_back(b, step.next), o))
    in
        chain(b, l, step.next, errors + miss)
    end

fun random_chains{n:nat} .<n>. (n: int(n), seed: int, total: Nat): Nat =
    if n = 0 then
        total
    else let
        var b: Buf = buf_make(32)
        val next = draw(24, b, seed)
        val len = buf_len(b)
        val errors = chain(b, len, 0, 0)
        val () = buf_free(b)
    in
        random_chains(n - 1, next, total + errors)
    end

implement utf8_test_boundaries() = let
    val errors: Nat = stray_cases() + random_chains(4000, 12345, 0)
in
    errors
end
