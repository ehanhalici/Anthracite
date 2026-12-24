(* os/memory.sats: the mapping of a range whose flags POSIX does not name, and the hints of madvise.
   Committing a range and giving it back are in os_posix/base/memory_posix.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/memory.sats"
staload "os_linux/base/machine_io_c.sats"

fn reserve_flags():<> uint = g0uint_lor(MAP_PRIVATE, g0uint_lor(MAP_ANONYMOUS, MAP_NORESERVE))

implement memory_reserve(bytes, range) = let
    val start = os_mmap(the_null_ptr, bytes, PROT_NONE, reserve_flags(), ~1, 0L)
in
    if start = MAP_FAILED then let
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

(* A hint the system does not take (an old kernel, one without huge pages) changes nothing. *)
fn advise{r,o,n:nat | o + n <= r}(
    range: MemoryRange(r),
    offset: llint(o),
    bytes: llint(n),
    advice: MemoryAdvice
):<!wrt> void = let
    (* the program does not depend on the answer *)
    val _ = os_madvise(address_after(range.start, offset), bytes, advice)
in
end

implement memory_prefer_large_pages(range, offset, bytes) =
    advise(range, offset, bytes, MADV_HUGEPAGE)

implement memory_prefer_small_pages(range, offset, bytes) =
    advise(range, offset, bytes, MADV_NOHUGEPAGE)

implement memory_make_resident(range, offset, bytes) =
    advise(range, offset, bytes, MADV_POPULATE_WRITE)

(* ---- The machine's memory ---- *)

(* The pages and the bytes of one, each held at a size no machine reaches (clamp), so that their product
   stays in 2^62; 0 for what the system does not tell. *)
stadef PAGES_MAX = 2199023255552
stadef PAGE_BYTES_MAX = 2097152

fn held{m:pos}(answer: I64, most: llint(m)):<> [v:nat | v <= m] llint(v) =
    if answer < 0LL then
        0LL
    else if answer > most then
        most
    else
        answer

fn product{p,b:nat | p <= PAGES_MAX; b <= PAGE_BYTES_MAX}(
    pages: llint(p),
    each: llint(b)
):<> [v:nat | v <= PAGES_MAX * PAGE_BYTES_MAX] llint(v) = let
    prval pf = mul_make{p,b}()
    prval () = arith_mul_nat_bound{PAGES_MAX,PAGE_BYTES_MAX}(pf)
in
    pages * each
end

implement memory_of_machine() =
    product(
        held(os_sysconf(_SC_PHYS_PAGES), 2199023255552LL),
        held(os_sysconf(_SC_PAGESIZE), 2097152LL)
    )
