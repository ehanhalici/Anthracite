#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "./../support/test_bytes.hats"
staload "core_runtime/kernel/arena.sats"

(* The proven range copies of mem.sats (bufn_copy, bufn_move, buf_append_range): the bytes of
   the typed source range arrive at the typed destination range, overlapping moves keep the
   source bytes (memmove), empty ranges at the very end move nothing, and the lengths of the
   copies are left as they were, and no byte is leaked. A range past a capacity is a type
   error (bufn_copy_range_type_error). The arena is turned off first (as in
   buf_append_at_contracts), so every Buf is its own libc block and an
   ANTHRACITE_SANITIZERS build sees any read or write past one. *)

#define CAPACITY 16

(* The number of failed checks among n. *)
typedef Errors(n:int) = [e:nat | e <= n] int(e)

fun expect(name: string, got: int, want: int): Errors(1) =
    if got = want then
        0
    else let
        val () = println!(
            "event=bufn_copy_contract status=failed case=",
            name,
            " got=",
            got,
            " want=",
            want
        )
    in
        1
    end

(* Byte i holds i + 1, for every i of the capacity. *)
fun fill{n:nat}{i:nat | i <= n} .<n-i>. (b: !BufN(n), i: int(i)): void =
    if i < bufn_capacity(b) then let
        val () = bufn_set(b, i, test_byte(i + 1))
    in
        fill(b, i + 1)
    end else
        ()

(* The sum of the bytes [i, n) weighted by their index, so a misplaced byte changes it. *)
fun digest{n:nat}{i:nat | i <= n} .<n-i>. (b: !BufN(n), i: int(i), acc: int): int =
    if i < bufn_capacity(b) then
        digest(b, i + 1, acc + ((i + 1) * bufn_get(b, i)))
    else
        acc

(* src bytes 5..8 (6, 7, 8, 9) land at dst 2..5; the rest of dst stays 0; the end is a no-op. *)
fun copies(): Errors(4) = let
    val dst = bufn_make(CAPACITY)
    val src = bufn_make(CAPACITY)
    val () = fill(src, 0)
    val () = bufn_copy(dst, 2, src, 5, 4)
    val () = bufn_copy(dst, CAPACITY, src, CAPACITY, 0)
    val first = expect("copy_first", bufn_get(dst, 2), 6)
    val last = expect("copy_last", bufn_get(dst, 5), 9)
    val sum = expect("copy_digest", digest(dst, 0, 0), 3 * 6 + 4 * 7 + 5 * 8 + 6 * 9)
    val len = expect("copy_len", bufn_len(dst), 0)
    val () = bufn_free(src)
    val () = bufn_free(dst)
in
    first + last + sum + len
end

(* Bytes 0..7 (1..8) moved forward by 2 over themselves, then bytes 4..11 back to 0. *)
fun moves(): Errors(4) = let
    val b = bufn_make(CAPACITY)
    val () = fill(b, 0)
    val () = bufn_move(b, 2, 0, 8)
    val forward_head = expect("move_forward_head", bufn_get(b, 2), 1)
    val forward_tail = expect("move_forward_tail", bufn_get(b, 9), 8)
    val () = bufn_move(b, 0, 4, 8)
    val back_head = expect("move_back_head", bufn_get(b, 0), 3)
    val back_tail = expect("move_back_tail", bufn_get(b, 7), 12)
    val () = bufn_free(b)
in
    forward_head + forward_tail + back_head + back_tail
end

(* Three source bytes appended after two pushed ones; the source keeps its own length. *)
fun appends(): Errors(4) = let
    var dst = buf_make(1)
    val () = buf_push(dst, 65)
    val () = buf_push(dst, 66)
    val src = bufn_make(CAPACITY)
    val () = fill(src, 0)
    val () = buf_append_range(dst, src, 10, 3)
    val () = buf_append_range(dst, src, CAPACITY, 0)
    val len = expect("append_len", buf_len(dst), 5)
    val head = expect("append_head", buf_peek(dst, 1), 66)
    val tail = expect("append_tail", buf_peek(dst, 4), 13)
    val src_len = expect("append_src_len", bufn_len(src), 0)
    val () = bufn_free(src)
    val () = buf_free(dst)
in
    len + head + tail + src_len
end

(* 0 when the arena is off (every Buf is its own libc block). *)
fun arena_off(): Errors(1) = let
    val off = @{enabled = false, reserve_cap = ARENA_RESERVE_AUTO, prefault = false}
in
    if arena_configure(off) then
        0
    else
        expect("arena_off", 0, 1)
end

implement main0() = let
    val libc = arena_off()
    val before = mem_live()
    val errors = libc + copies() + moves() + appends()
    val leaked = expect("leaked_bytes", mem_live() - before, 0)
in
    println!("event=bufn_copy_contracts errors=", errors + leaked)
end
