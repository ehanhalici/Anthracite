#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_bytes.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "text/utf8/utf8_contracts.sats"

fun one{n:nat | n >= 1}(b: !BufN(n), cp: int): int(1) = let
    val () = bufn_set(b, 0, test_byte(cp))
in
    1
end

fun two{n:nat | n >= 2}(b: !BufN(n), cp: int): int(2) = let
    val () = bufn_set(b, 0, test_byte(192 + (cp / 64)))
    val () = bufn_set(b, 1, test_byte(128 + (cp % 64)))
in
    2
end

fun three{n:nat | n >= 3}(b: !BufN(n), cp: int): int(3) = let
    val () = bufn_set(b, 0, test_byte(224 + (cp / 4096)))
    val () = bufn_set(b, 1, test_byte(128 + ((cp / 64) % 64)))
    val () = bufn_set(b, 2, test_byte(128 + (cp % 64)))
in
    3
end

fun four{n:nat | n >= 4}(b: !BufN(n), cp: int): int(4) = let
    val () = bufn_set(b, 0, test_byte(240 + (cp / 262144)))
    val () = bufn_set(b, 1, test_byte(128 + ((cp / 4096) % 64)))
    val () = bufn_set(b, 2, test_byte(128 + ((cp / 64) % 64)))
    val () = bufn_set(b, 3, test_byte(128 + (cp % 64)))
in
    4
end

(* A scratch buffer too small for the encoding writes nothing and reports 0 bytes. *)
fun encode{n:nat}(b: !BufN(n), cp: int): [c:nat | c <= 4] int(c) = let
    val cap = bufn_capacity(b)
in
    if ilt(cp, 128) then
        (if cap >= 1 then one(b, cp) else 0)
    else if ilt(cp, 2048) then
        (if cap >= 2 then two(b, cp) else 0)
    else if ilt(cp, WORD16_MODULUS) then
        (if cap >= 3 then three(b, cp) else 0)
    else
        (if cap >= 4 then four(b, cp) else 0)
end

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

implement utf8_test_write(b, cp) = let
    val () = buf_index_var(b)
    val count = encode(b, cp)
    val () = buf_unindex_var(b)
    val () = extend_checked(b, count)
in
    count
end
