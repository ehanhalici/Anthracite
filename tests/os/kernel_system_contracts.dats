(* The runner of tests/os/verify_kernel_system.py: what the runtime kernel asks of the system, through the
   faces it asks by. KERNEL_CONTRACT names what to do; the script watches the calls, and lets some fail. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "os/counters.sats"
staload "os/machine.sats"
staload "os/memory.sats"
staload "os/process.sats"
staload "os/threads.sats"
staload "core_runtime/kernel/arena.sats"
staload "core_runtime/workers.sats"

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

(* ---- Threads and their clocks ---- *)

fn clock(): void = let
    val first = monotonic_time()
    val second = monotonic_time()
in
    println!("time=", first, " forward=", second >= first, " none=", thread_time(0LL))
end

fn pause(): void = let
    val short = thread_pause(1500)
    val long = thread_pause(2147483647)
in
    println!("none=", thread_pause(0), " short=", short, " long=", long)
end

(* The processor is kept busy until the clock shows this much more, in at most k looks. *)
fun busy_until{k:nat} .<k>. (time: llint, left: int(k)): void =
    if left > 0 then (
        if monotonic_time() < time then
            busy_until(time, left - 1)
        else
            ()
    ) else
        ()

fn busy_body(word: ptr):<1> ptr = let
    val () = println!("word=", ptr_isnot_null(word))
    val () = busy_until(g0int_add_llint(monotonic_time(), 200000000LL), 2000000000)
in
    word
end

(* The same for a thread that runs for as long as the program does (thread_start). *)
fn lasting_body(word: ptr):<1> ptr = let
    val word = busy_body(word)
    (* cut short or not, the program has ended by then *)
    val _ = thread_pause(2147483647)
in
    word
end

(* How long a thread that does nothing but work ran in the 100 ms it was given. *)
fn thread(): void = let
    var timer: ThreadTimer?
in
    case+ thread_start(lasting_body, the_null_ptr, timer) of
    | ThreadStarted() => let
            prval () = opt_unsome(timer)
            val _ = thread_pause(100000)
        in
            println!("ran=", thread_time(timer), " timer=", timer <> 0LL)
        end
    | ThreadRefused() => let
            prval () = opt_unnone(timer)
        in
            println!("thread=refused")
        end
end

fn detached(): void =
    case+ thread_start_detached(busy_body, the_null_ptr) of
    | ThreadStarted() => let
            val _ = thread_pause(100000)
        in
            println!("detached=started")
        end
    | ThreadRefused() => println!("detached=refused")

(* A pool of four, or of as many as the system lets start. *)
fn pool(): void =
    if workers_configure_flat(4, 0, 0, 1, 1) then let
        val count = workers_ensure()
    in
        println!("workers=", count, " active=", workers_active() <= count)
    end else
        println!("event=kernel_system status=failed reason=pool_size")

(* ---- The machine and the counters of a processor ---- *)

fn machine(): void = let
    val survey = machine_survey()
    val () = println!("cores=", survey.cores, " share=", machine_cache_share(0) > 0)
in
    machine_pin_self(0)
end

fn counted(event: CounterEvent): void = let
    val counter = counter_open(event)
in
    if counter >= 0 then let
        val () = counter_start(counter)
        val () = counter_stop(counter)
    in
        println!("counted=", counter_value(counter))
    end else
        println!("counter=none")
end

fn counters(): void = let
    val () = counted(CountCycles())
    val () = counted(CountInstructions())
in
    counted(CountCacheMisses())
end

fn asked(what: string): void =
    if cstr_same(what, "memory") then
        memory()
    else if cstr_same(what, "wide") then
        wide()
    else if cstr_same(what, "arena") then
        arena()
    else if cstr_same(what, "clock") then
        clock()
    else if cstr_same(what, "pause") then
        pause()
    else if cstr_same(what, "thread") then
        thread()
    else if cstr_same(what, "detached") then
        detached()
    else if cstr_same(what, "pool") then
        pool()
    else if cstr_same(what, "machine") then
        machine()
    else if cstr_same(what, "counters") then
        counters()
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
