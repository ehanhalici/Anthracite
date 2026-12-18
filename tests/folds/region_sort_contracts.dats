#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/folding/fold_region.sats"
#include "data_ast/folding/private/fold_region/regions_merge_sort.hats"

macdef TERNARY_CASE_COUNT = 6561 (* Every eight-owner sequence over {-1,0,1}. *)
macdef SIGNED_OWNER_MAX = 2147483647
macdef SIGNED_OWNER_MIN = ~2147483647 - 1

fun owner_fixture(index: int, count: int, code: int): int =
    if ieq(code, ~2) then (
        if ieq(index % 2, 0) then
            SIGNED_OWNER_MAX
        else
            SIGNED_OWNER_MIN
    ) else if ilt(code, 0) then
        (count - index)
    else
        ((code % 3) - 1)

(* Record i occupies FR_ENTRY_WORDS words; the guard 16*i+16 <= capacity proves all four fields. *)
fun fill{c,n,i:nat | 16 * (n + i) <= c} .<n>. (
    left: int(n),
    b: !BufN(c),
    index: int(i),
    count: int,
    code: int
): void =
    if left > 0 then let
        val owner = owner_fixture(index, count, code)
        val () = bufn_set32(b, FR_ENTRY_WORDS * index + FR_OWNER, owner)
        val () = bufn_set32(b, FR_ENTRY_WORDS * index + FR_END, index + 1)
        val () = bufn_set32(b, FR_ENTRY_WORDS * index + FR_OFFSET, index)
        val () = bufn_set32(b, FR_ENTRY_WORDS * index + FR_KIND, index % 3)
    in
        fill(left - 1, b, index + 1, count, if ilt(code, 0) then code else (code / 3))
    end else
        ()

fun ordered{c,i:nat | 16 * i + 16 <= c}(
    b: !BufN(c),
    index: int(i),
    owner: int,
    identity: int
): bool =
    if index = 0 then
        true
    else let
        val previous = bufn_get32(b, FR_ENTRY_WORDS * (index - 1) + FR_OWNER)
    in
        ilt(previous, owner)
            orelse (ieq(previous, owner)
                andalso ilt(bufn_get32(b, FR_ENTRY_WORDS * (index - 1) + FR_OFFSET), identity))
    end

(* The record carries a distinct source identity whose original owner and derived fields match;
   the identity read from the data is range-checked against the two side tables before use. *)
fun record_ok{c,o,s,i:nat | 16 * i + 16 <= c}(
    b: !BufN(c),
    original: !BufN(o),
    seen: !BufN(s),
    index: int(i),
    identity: int,
    owner: int,
    count: int
): bool = let
    val [id:int] ident = airlock_int(identity)
in
    if ident >= 0 then (
        if ident < bufn_capacity(seen) then let
            val fresh = ieq(bufn_get(seen, ident), 0)
            val () = bufn_set(seen, ident, 1)
            val source =
                if 16 * ident + 4 <= bufn_capacity(original) then
                    ieq(owner, bufn_get32(original, FR_ENTRY_WORDS * ident))
                else
                    false
        in
            ilt(ident, count)
                andalso fresh
                andalso source
                andalso ieq(bufn_get32(b, FR_ENTRY_WORDS * index + FR_END), ident + 1)
                andalso ieq(bufn_get32(b, FR_ENTRY_WORDS * index + FR_KIND), ident % 3)
        end else
            false
    ) else
        false
end

fun verify{c,o,s,n,i:nat} .<n>. (
    left: int(n),
    b: !BufN(c),
    original: !BufN(o),
    seen: !BufN(s),
    index: int(i),
    count: int,
    errors: Nat
): Nat =
    if left > 0 then (
        if 16 * index + 16 <= bufn_capacity(b) then let
            val owner = bufn_get32(b, FR_ENTRY_WORDS * index + FR_OWNER)
            val identity = bufn_get32(b, FR_ENTRY_WORDS * index + FR_OFFSET)
            val sorted = ordered(b, index, owner, identity)
            val record = record_ok(b, original, seen, index, identity, owner, count)
            val error: Nat = test_miss(sorted andalso record)
        in
            verify(left - 1, b, original, seen, index + 1, count, errors + error)
        end else
            verify(left - 1, b, original, seen, index + 1, count, errors + 1)
    ) else
        errors

fun verify_checked{c,o,s:nat}(
    count: int,
    b: !BufN(c),
    original: !BufN(o),
    seen: !BufN(s)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        verify(n, b, original, seen, 0, count, 0)
    else
        1
end

(* As many bytes as both capacities hold, from the start of src to the start of dst. *)
fun copy_capacity{n,m:nat}(dst: !BufN(n), src: !BufN(m)): void =
    if bufn_capacity(dst) <= bufn_capacity(src) then
        bufn_copy(dst, 0, src, 0, bufn_capacity(dst))
    else
        bufn_copy(dst, 0, src, 0, bufn_capacity(src))

fun check_sorted(b: &Buf >> _, count: int): Nat = let
    val size = buf_len(b)
    val original = buf_make(size)
    val bs = buf_index_open(b)
    and os = buf_index_open(original)
    val () = copy_capacity(os, bs)
    val () = b := buf_index_close(bs)
    val () = regions_sort_in_place(b)
    val seen = buf_make(airlock_int(count))
    val bi = buf_index_open(b)
    and si = buf_index_open(seen)
    val errors: Nat = verify_checked(count, bi, os, si)
    val () = bufn_free(si)
    val () = bufn_free(os)
    val () = b := buf_index_close(bi)
in
    errors
end

fun run_case(count: int, code: int): Nat = let
    val before = mem_live()
    val [n:int] cnt = airlock_int(count)
    val errors = (
        if cnt >= 1 then let
            val bn = bufn_make(16 * cnt)
            val () = bufn_set_len(bn, 16 * cnt)
            val () = fill(cnt, bn, 0, count, code)
            var b: Buf = buf_index_close(bn)
            val errors: Nat = check_sorted(b, count)
            val () = buf_free(b)
        in
            errors
        end else let
            var b: Buf = buf_make(0)
            val () = buf_clear(b)
            val errors: Nat = check_sorted(b, count)
            val () = buf_free(b)
        in
            errors
        end
    ): Nat
    val leak = test_miss(ieq(before, mem_live()))
in
    errors + leak
end

fun exhaustive{n:nat} .<n>. (left: int(n), code: int, acc: Nat): Nat =
    if left > 0 then
        exhaustive(left - 1, code + 1, acc + run_case(8, code))
    else
        acc

fun growth{n:nat} .<n>. (left: int(n), count: int, acc: Nat): Nat =
    if left > 0 then let
        val errors: Nat = run_case(count, ~1)
        val () = println!("event=region_sort count=", count, " errors=", errors)
    in
        growth(left - 1, count * 2, acc + errors)
    end else
        acc

implement main0() = let
    val small: Nat = run_case(0, 0) + run_case(1, 0) + run_case(8, ~2)
    val errors: Nat = small + exhaustive(TERNARY_CASE_COUNT, 0, 0) + growth(17, 1, 0)
    val () = println!("event=region_sort_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
