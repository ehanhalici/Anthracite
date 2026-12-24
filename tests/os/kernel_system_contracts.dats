(* The runner of tests/os/verify_kernel_system.py: what the runtime kernel asks of the system, through the
   faces it asks by. KERNEL_CONTRACT names what to do; the script watches the calls, and lets some fail. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "os/memory.sats"
staload "os/process.sats"
staload "core_runtime/kernel/arena.sats"

(* ---- Memory ---- *)

fn answer_word{b:bool}(answer: MemoryAnswer(b)): string =
    case+ answer of
    | MemoryGiven() => "given"
    | MemoryRefused() => "refused"

(* Every call of the face once, over a range of 4 MiB, and a commit of what was given back. *)
fn range_used(range: MemoryRange(4194304)): void = let
    val () = println!("commit=", answer_word(memory_commit(range, 2097152LL, 1048576LL)))
    val () = memory_prefer_large_pages(range, 2097152LL, 1048576LL)
    val () = memory_prefer_small_pages(range, 2097152LL, 524288LL)
    val () = memory_make_resident(range, 2097152LL, 4096LL)
    val () = memory_release(range)
in
    println!("commit_after_release=", answer_word(memory_commit(range, 0LL, 4096LL)))
end

fn memory(): void = let
    var range: MemoryRange(4194304)?
    val () = println!("machine=", memory_of_machine())
in
    case+ memory_reserve(4194304LL, range) of
    | MemoryGiven() => let
            prval () = opt_unsome(range)
            val () = println!("reserve=given")
        in
            range_used(range)
        end
    | MemoryRefused() => let
            prval () = opt_unnone(range)
        in
            println!("reserve=refused")
        end
end

(* A range of 8 GiB, given back at once. *)
fn wide(): void = let
    var range: MemoryRange(8589934592)?
in
    case+ memory_reserve(8589934592LL, range) of
    | MemoryGiven() => let
            prval () = opt_unsome(range)
            val () = memory_release(range)
        in
            println!("reserve=given")
        end
    | MemoryRefused() => let
            prval () = opt_unnone(range)
        in
            println!("reserve=refused")
        end
end

(* ---- The allocator over it ---- *)

#define BLOCK_BYTES 41943040

(* Blocks of 40 MiB, all held to the end of the run: more than the first commit of the arena. *)
fun blocks{n:nat} .<n>. (left: int(n)): void =
    if left > 0 then let
        val block = arena_malloc(i2sz(BLOCK_BYTES))
        val () = println!("block=", ptr_isnot_null(block))
    in
        blocks(left - 1)
    end else
        println!("committed=", arena_stat(1), " fallbacks=", arena_stat(5))

fn arena(): void = let
    val small = arena_malloc(i2sz(100))
    val () = println!("small=", ptr_isnot_null(small))
    val () = arena_free(small)
    val () = println!("enabled=", arena_stat(6), " reserved=", arena_stat(0))
in
    blocks(4)
end

fn asked(what: string): void =
    if cstr_same(what, "memory") then
        memory()
    else if cstr_same(what, "wide") then
        wide()
    else if cstr_same(what, "arena") then
        arena()
    else
        println!("event=kernel_system status=failed reason=usage")

implement main0() = let
    val what = environment_value("KERNEL_CONTRACT")
in
    if stropt_is_some(what) then
        asked(stropt_unsome(what))
    else
        println!("event=kernel_system status=failed reason=usage")
end
