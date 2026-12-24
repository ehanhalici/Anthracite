#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "os/process.sats"
#include "mem_array.hats"

(* Typed arrays are charged to mem_live (mem.sats, mem_array.hats): a make raises the calling
   thread's live bytes by count * sizeof(element), a growth moves the charge to the new count,
   and the release gives back exactly what was charged, so a balanced run ends where it began.
   (Forgetting the release is a type error: mem_array_leak_type_error.)

   With more arguments the run asks for more than SZ_MAX bytes and must stop with
   event=mem_capacity status=failed (mem_capacity_abort): 2 = a Buf growth, 3 = a typed array
   (refused before anything is allocated). *)

(* The number of failed checks among n. *)
typedef Errors(n:int) = [e:nat | e <= n] int(e)

fun expect(name: string, got: int, want: int): Errors(1) =
    if got = want then
        0
    else let
        val () = println!(
            "event=mem_array_contract status=failed case=",
            name,
            " got=",
            got,
            " want=",
            want
        )
    in
        1
    end

(* Live bytes above a mark taken before (negative when below it). *)
fun above{m:nat}(mark: int(m)): int = mem_live() - mark

#define INT_BYTES 4
#define FIRST_COUNT 100
#define GROWN_COUNT 250
#define FILL 7

(* make, grow (the copied prefix and the new fill both read back), release. *)
fun element_arrays(): Errors(5) = let
    val mark = mem_live()
    val rows = mem_array_make_elt<int>(i2sz(FIRST_COUNT), FILL)
    val made = expect("make_elt", above(mark), FIRST_COUNT * INT_BYTES)
    val () = arrayptr_set_at<int>(rows, i2sz(FIRST_COUNT - 1), FILL + 1)
    val grown = mem_array_grow<int>(rows, i2sz(FIRST_COUNT), i2sz(GROWN_COUNT), FILL)
    val moved = expect("grow", above(mark), GROWN_COUNT * INT_BYTES)
    val kept = expect("grow_copy", arrayptr_get_at<int>(grown, i2sz(FIRST_COUNT - 1)), FILL + 1)
    val filled = expect("grow_fill", arrayptr_get_at<int>(grown, i2sz(GROWN_COUNT - 1)), FILL)
    val () = mem_array_free<int>(grown, i2sz(GROWN_COUNT))
in
    made + moved + kept + filled + expect("free", above(mark), 0)
end

#define RANGE_COUNT 10
#define SLOT_COUNT 16

(* The other makers: a range, an uninitialized block, a list. *)
fun other_arrays(): Errors(6) = let
    val mark = mem_live()
    val range = mem_array_make_range(RANGE_COUNT)
    val ranged = expect("make_range", above(mark), RANGE_COUNT * INT_BYTES)
    val () = mem_array_free<intBtw(0,RANGE_COUNT)>(range, i2sz(RANGE_COUNT))
    val range_freed = expect("free_range", above(mark), 0)
    val (pf, pfgc | p) = mem_array_ptr_alloc<int>(i2sz(SLOT_COUNT))
    val slots = expect("ptr_alloc", above(mark), SLOT_COUNT * INT_BYTES)
    val () = mem_array_ptr_free<int>(pf, pfgc | p, i2sz(SLOT_COUNT))
    val slots_freed = expect("ptr_free", above(mark), 0)
    val listed = mem_array_make_list_vt<int>(3, $list_vt{int}(1, 2, 3))
    val from_list = expect("make_list_vt", above(mark), 3 * INT_BYTES)
    val () = mem_array_free<int>(listed, i2sz(3))
in
    ranged + range_freed + slots + slots_freed + from_list + expect("free_list", above(mark), 0)
end

#define BUF_BYTES 32

(* A Buf is charged as before, and its capacity and length are sizes by type: their sum is
   proven to fit an int with no run-time test. *)
fun buffers(): Errors(3) = let
    val mark = mem_live()
    var b = buf_make(BUF_BYTES)
    val () = buf_extend(b, 3)
    val made = expect("buf_make", above(mark), BUF_BYTES)
    val sized = expect("buf_sizes", buf_cap(b) + buf_len(b), BUF_BYTES + 3)
    val () = buf_free(b)
in
    made + sized + expect("buf_free", above(mark), 0)
end

#define HUGE_INT_COUNT 268435456

(* More than SZ_MAX bytes: neither returns (the process stops). *)
fun refused{k:int | k >= 2; k <= 3}(k: int(k)): void =
    if k = 2 then let
        var b = buf_make(1)
        val () = buf_extend(b, SZ_MAX_VALUE + k)
    in
        buf_free(b)
    end else let
        val rows = mem_array_make_elt<int>(i2sz(HUGE_INT_COUNT), 0)
    in
        mem_array_free<int>(rows, i2sz(HUGE_INT_COUNT))
    end

implement main0() = let
    val k = airlock_int(argument_count())
in
    if k = 1 then let
        val errors = element_arrays() + other_arrays() + buffers()
    in
        println!("event=mem_array_contracts errors=", errors)
    end else if k >= 2 then (
        if k <= 3 then let
            val () = refused(k)
        in
            println!("event=mem_array_contracts status=not_stopped mode=", k)
        end else
            println!("event=mem_array_contracts status=failed reason=argc value=", k)
    ) else
        println!("event=mem_array_contracts status=failed reason=argc value=", k)
end
