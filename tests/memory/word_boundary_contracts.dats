#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "os/fs.sats"

staload "os/cstr.sats"

macdef TEST_INT_MAX = 2147483647
macdef TEST_INT_MIN = ~2147483647 - 1
macdef FIRST_WORD = 16909060 (* 0x01020304 *)
macdef SECOND_WORD = 84281096 (* 0x05060708 *)

(* Probe map: the former probes of buf_set32 / buf_get32 (word offsets, last word of every
   capacity) are probes of bufn_set32 / bufn_get32 on the indexed owner; the C ABI accessors
   (mem_i32 ...) are still probed with out-of-range indices.
   The "out-of-bounds Buf access stops the process" probe (buf_bounds_abort) has no replacement
   run-time probe: bufn_set32 / bufn_get32 require 4*i+4 <= n, so an out-of-range word index is
   rejected by the type checker and cannot be written. The float store (bufn_set_f32, mem_set_f32)
   is the same: bufn_set_f32_range_type_error. *)
fun rejected_index(index: int): int = let
    val b = bufn_make(8)
    val () = bufn_set32(b, 0, FIRST_WORD)
    val () = bufn_set32(b, 1, SECOND_WORD)
    val p = bufn_ptr(b)
    val capacity = bufn_capacity(b)
    (* The C ABI accessors reject without overflow. *)
    val reads = ieq(mem_i32(p, capacity, index), 0)
    val () = mem_set_i32(p, capacity, index, ~1)
    val unchanged = ieq(bufn_get32(b, 0), FIRST_WORD) andalso ieq(bufn_get32(b, 1), SECOND_WORD)
    val () = bufn_free(b)
in
    if reads andalso unchanged then 0 else 1
end

(* A float stored in the last word of a capacity: its bits (1.0 is 0x3F800000), the word before kept. *)
fun float_word(): int = let
    val b = bufn_make(8)
    val () = bufn_set32(b, 0, FIRST_WORD)
    val () = bufn_set_f32(b, 1, 1.0f)
    val ok = ieq(bufn_get32(b, 0), FIRST_WORD) andalso ieq(bufn_get32(b, 1), 1065353216)
    val () = bufn_free(b)
in
    if ok then 0 else 1
end

(* Walk to the last whole word i of the capacity (4*i+4 <= n), store and read it back, and check
   that the word after it is rejected by the C ABI reader. *)
fun last_word{n:nat}{i:nat | 4 * i + 4 <= n} .<n-4*i>. (b: !BufN(n), i: int(i)): bool =
    if bufn_capacity(b) >= 4 * i + 8 then
        last_word(b, i + 1)
    else let
        val () = bufn_set32(b, i, FIRST_WORD)
        val valid = ieq(bufn_get32(b, i), FIRST_WORD)
        val rejected = ieq(mem_i32(bufn_ptr(b), bufn_capacity(b), i + 1), 0)
    in
        valid andalso rejected
    end

fun probe_capacity{n:pos}(b: !BufN(n)): bool =
    if bufn_capacity(b) >= 4 then
        last_word(b, 0)
    else
        ieq(mem_i32(bufn_ptr(b), bufn_capacity(b), 0), 0)

fun capacities{k:nat}{c:pos} .<k>. (left: int(k), capacity: int(c), acc: int): int =
    if left > 0 then let
        val b = bufn_make(capacity)
        val ok = probe_capacity(b)
        val () = bufn_free(b)
    in
        capacities(left - 1, capacity + 1, acc + ((if ok then 0 else 1): int))
    end else
        acc

implement main0() = let
    val before = mem_live()
    val extremes = rejected_index(TEST_INT_MAX) + rejected_index(TEST_INT_MIN)
    val multiply =
        rejected_index(TEST_INT_MAX / WORD32_BYTES)
            + rejected_index((TEST_INT_MAX / WORD32_BYTES) + 1)
    val near_end = rejected_index(2) + rejected_index(~1)
    val errors = (extremes + multiply) + (near_end + capacities(12, 1, 0)) + float_word()
    val ok = ieq(errors, 0) andalso ieq(before, mem_live())
    val () = println!("event=word_boundary_contracts ok=", ok)
in
    if ok then () else exit(1)
end
