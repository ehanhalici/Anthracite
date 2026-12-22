(* Contracts of buf_append_at (below; the application no longer uses it, so it lives here,
   built on mem.sats's public faces): the source range [st, st+n) is read only when it
   lies inside the source's capacity; bytes past the length but inside the capacity are the
   allocation's zeroed bytes and are copied as they are. A range that does not fit
   (negative start, negative count, past the capacity, including the spare terminator byte)
   copies nothing, leaves the destination as it was and is logged (event=buf_append_at
   status=rejected); an empty count is a no-op wherever it starts.

   The arena is turned off first (arena_configure, enabled = false), so every Buf is its
   own libc block: an AddressSanitizer build (ANTHRACITE_SANITIZERS=ON) sees a read past
   the block, which the arena's large segments would hide. Without a sanitizer the same
   defect shows as bytes appended to the destination (its length grows): every check
   below compares the destination's length and bytes. Each case is reported on stderr
   before the next one runs, so a crash names the case that caused it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
#include "./../support/test_bytes.hats"
staload "core_runtime/kernel/arena.sats"

#define SOURCE_CAPACITY 16
#define DEST_CAPACITY 4
#define DEST_PREFIX_BYTES 2
#define LETTER_A 65
#define LETTER_X 120

(* ---- buf_append_at: append the bytes [st, st+n) of src ----
   The range is read only when it lies inside src's capacity (0 <= st, 0 <= n, st + n <=
   capacity; bytes past the length are the zeroed or earlier-written bytes of the
   allocation). Any other range copies nothing, leaves dst as it was and logs
   event=buf_append_at status=rejected reason=negative_start|negative_count|past_capacity
   fallback=nothing_copied; n = 0 is a no-op wherever st lies. *)

fn append_reject_reason(st: int, n: int): string =
    if st < 0 then
        "negative_start"
    else if n < 0 then
        "negative_count"
    else
        "past_capacity"

(* The range is not read: the destination keeps its bytes and its length. *)
fn append_rejected(st: int, n: int, cap: int): void =
    println!(
        "event=buf_append_at status=rejected reason=",
        append_reject_reason(st, n),
        " start=",
        st,
        " count=",
        n,
        " capacity=",
        cap,
        " fallback=nothing_copied"
    )

(* The range is parsed once against the source's capacity m, so the proven copy
   (buf_append_range, s + k <= m) never leaves the allocation. *)
fn append_in{m:nat}{s,k:int}(dst: &Buf >> _, src: !BufN(m), st: int(s), n: int(k)): void = let
    val c = bufn_capacity(src)
in
    if st < 0 then
        append_rejected(st, n, c)
    else if st > c then
        append_rejected(st, n, c)
    else if n < 0 then
        append_rejected(st, n, c)
    else if n > c - st then
        append_rejected(st, n, c)
    else
        buf_append_range(dst, src, st, n)
end

fn buf_append_at{s,k:int}(dst: &Buf >> _, src: !Buf, st: int(s), n: int(k)): void =
    if n = 0 then
        ()
    else let
        val () = buf_index_borrow(src)
        val () = append_in(dst, src, st, n)
        val () = buf_unindex_borrow(src)
    in
    end

(* src: capacity SOURCE_CAPACITY, length len, bytes 'A', 'B', ... *)
fun push_letters{k:nat} .<k>. (b: &Buf >> _, c: int, k: int(k)): void =
    if k > 0 then let
        val () = buf_push(b, test_byte(c))
    in
        push_letters(b, c + 1, k - 1)
    end else
        ()

fun source_of{k:nat}(len: int(k)): Buf = let
    var b = buf_make(SOURCE_CAPACITY)
    val () = push_letters(b, LETTER_A, len)
in
    b
end

(* dst holds "xy" so a rejected append is seen to keep the bytes it already had. *)
fun dest_prefixed(): Buf = let
    var b = buf_make(DEST_CAPACITY)
    val () = push_letters(b, LETTER_X, DEST_PREFIX_BYTES)
in
    b
end

(* The prefix "xy" is still at the start of the destination. *)
fun prefix_from{k:nat} .<k>. (dst: !Buf, at: int, c: int, k: int(k)): bool =
    if k > 0 then
        buf_byte_is(dst, airlock_int(at), test_byte(c))
            andalso prefix_from(dst, at + 1, c + 1, k - 1)
    else
        true

fun prefix_kept(dst: !Buf): bool = prefix_from(dst, 0, LETTER_X, DEST_PREFIX_BYTES)

(* Source byte i as source_of wrote it: a letter below the length, the zeroed allocation
   past it. *)
fun source_byte(len: int, i: int): int = if ilt(i, len) then (LETTER_A + i) else 0

(* The destination holds source bytes i, i+1, ... from at on. *)
fun copied_from{k:nat} .<k>. (dst: !Buf, at: int, len: int, i: int, k: int(k)): bool =
    if k > 0 then
        buf_byte_is(dst, airlock_int(at), test_byte(source_byte(len, i)))
            andalso copied_from(dst, at + 1, len, i + 1, k - 1)
    else
        true

(* One case: append [st, st+n) of a source with length len; want is the number of bytes
   the call must add (0 for a rejected or empty range), source bytes st, st+1, ... *)
fun case_ok{k,w:nat}(name: string, len: int(k), st: int, n: int, want: int(w)): Nat = let
    val () = prerrln!("event=buf_append_at_case name=", name, " st=", st, " n=", n)
    val src = source_of(len)
    var dst = dest_prefixed()
    val () = buf_append_at(dst, src, airlock_int(st), airlock_int(n))
    val got = buf_len(dst)
    val kept = prefix_kept(dst)
    val copied = copied_from(dst, DEST_PREFIX_BYTES, len, st, want)
    val ok = ieq(got, DEST_PREFIX_BYTES + want) andalso kept andalso copied
    val () = prerrln!("event=buf_append_at_case name=", name, " length=", got, " ok=", ok)
    val () = buf_free(src)
    val () = buf_free(dst)
in
    test_miss(ok)
end

(* Ranges inside the capacity: the bytes are appended after the prefix. Sixteen pushes
   grow the source past SOURCE_CAPACITY (a push keeps room for the terminator). *)
fun valid_cases(): Nat =
    case_ok("whole", 8, 0, 8, 8)
        + case_ok("middle", 8, 2, 4, 4)
        + case_ok("tail", 8, 5, 3, 3)
        + case_ok("sixteen", SOURCE_CAPACITY, 0, SOURCE_CAPACITY, SOURCE_CAPACITY)
        + case_ok("past_length_inside_capacity", 4, 0, 12, 12)
        + case_ok("start_at_length", 4, 4, 2, 2)
        + case_ok("up_to_capacity", 8, 12, 4, 4)

(* Nothing to copy: a no-op wherever the start is. *)
fun empty_cases(): Nat =
    case_ok("empty_inside", 8, 3, 0, 0)
        + case_ok("empty_at_length", 8, 8, 0, 0)
        + case_ok("empty_past_capacity", 8, 99, 0, 0)
        + case_ok("empty_negative_start", 8, ~1, 0, 0)

(* Rejected: the range does not lie inside the source's capacity. one_past_capacity ends
   on the spare terminator byte (inside the allocation, outside the capacity). *)
fun rejected_cases(): Nat =
    case_ok("negative_count", 8, 0, ~1, 0)
        + case_ok("one_past_capacity", 8, 12, 5, 0)
        + case_ok("past_capacity", SOURCE_CAPACITY, 10, 64, 0)
        + case_ok("start_past_capacity", 8, SOURCE_CAPACITY, 4, 0)
        + case_ok("negative_start", 8, ~4, 4, 0)

implement main0() = let
    val off = @{enabled = false, reserve_cap = ARENA_RESERVE_AUTO, prefault = false}
    val libc = test_miss(arena_configure(off))
    val before = mem_live()
    val errors = libc + valid_cases() + empty_cases() + rejected_cases()
    val leaked = test_miss(ieq(before, mem_live()))
    val total = errors + leaked
    val () = println!("event=buf_append_at_contracts errors=", total)
in
    if total = 0 then () else exit(1)
end
