(* os/memory.sats over the virtual memory of Windows. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/memory.sats"
staload "os_win/base/numbers.sats"
staload "os_win/base/process_c.sats"
#include "foundation/checked_ix.hats"

implement memory_reserve(bytes, range) = let
    val start = os_virtual_alloc(the_null_ptr, bytes, MEM_RESERVE, PAGE_NOACCESS)
in
    if start = the_null_ptr then let
        prval () = opt_none(range)
    in
        MemoryRefused()
    end else let
        val () = range.start := start
        val () = range.bytes := bytes
        prval () = opt_some(range)
    in
        MemoryGiven()
    end
end

(* An offset in two parts, the whole GiB and the rest: the prelude adds a size_t to an address, and makes one of an
   int. *)
macdef GIB = 1073741824LL

fn after{o:nat | o < 2305843009213693952}(start: ptr, offset: llint(o)):<> ptr = let
    prval () = quotient_le{o,1073741824}()
    prval () = quotient_mul_le{o}{1073741824}()
    val whole = i2sz(int_of_llint(offset / GIB))
    val rest = i2sz(int_of_llint(offset % GIB))
in
    ptr_add<byte>(start, g0uint_add_size(g0uint_mul_size(whole, i2sz(1073741824)), rest))
end

(* No machine has addresses for 2^61 bytes. *)
implement memory_commit(range, offset, bytes) =
    if offset >= 2305843009213693952LL then
        MemoryRefused()
    else if os_virtual_alloc(after(range.start, offset), bytes, MEM_COMMIT, PAGE_READWRITE)
        = the_null_ptr
    then
        MemoryRefused()
    else
        MemoryGiven()

implement memory_release(range) = let
    (* no error: the range is one the system gave *)
    val _ = os_virtual_free(range.start, 0LL, MEM_RELEASE)
in
end

(* Large pages want a right a person's programs do not have, and a page of a program's own is only made by its
   first use: there is no hint to give. *)
implement memory_prefer_large_pages(range, offset, bytes) = ()

implement memory_prefer_small_pages(range, offset, bytes) = ()

implement memory_make_resident(range, offset, bytes) = ()

(* The pages and the bytes of one, each held at a size no machine reaches (clamp), so that their product stays in
   2^62. *)
stadef PAGES_MAX = 2199023255552
stadef PAGE_BYTES_MAX = 2097152

fn held{m:nat}{v:nat}(v: llint(v), most: llint(m)):<> [r:nat | r <= m] llint(r) =
    if v > most then most else v

fn product{p,b:nat | p <= PAGES_MAX; b <= PAGE_BYTES_MAX}(
    pages: llint(p),
    each: llint(b)
):<> [v:nat | v <= PAGES_MAX * PAGE_BYTES_MAX] llint(v) = let
    prval pf = mul_make{p,b}()
    prval () = arith_mul_nat_bound{PAGES_MAX,PAGE_BYTES_MAX}(pf)
in
    pages * each
end

implement memory_of_machine() = let
    var memory: MachineMemory?
    val size = g0uint2uint_size_uint(sizeof<MachineMemory>)
in
    if os_machine_memory(memory, size) != 0 then let
        prval () = opt_unsome(memory)
        val bytes = product(
            held(whole_number(memory.PhysicalTotal), 2199023255552LL),
            held(whole_number(memory.PageSize), 2097152LL)
        )
        prval () = topize(memory)
    in
        bytes
    end else let
        prval () = opt_unnone(memory)
    in
        0LL
    end
end
