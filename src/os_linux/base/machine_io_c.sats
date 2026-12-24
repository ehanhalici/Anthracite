%{#
#include "os_linux/base/machine.cats"
#include <sys/mman.h>
#include <linux/mman.h>

/* sys/mman.h tells of it only past POSIX; the declaration alone, checked by c_bindings.py. */
extern int madvise(void *, size_t, int);
%}

(* What Linux is asked about the machine, as it answers: of machine_linux.dats, only the block that turns
   each answer into a typed one imports this. *)
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

(* A C long, whatever it holds. *)
typedef Long = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)

fun k_text{i:nat | i < 262144}(i: int i):<!ref> int = "mac#anth_m_text"
fun k_open_path():<!wrt> I32 = "mac#anth_m_open_path"
fun k_read_text{o,n:nat | o + n <= 262144}(
    fd: int,
    off: int o,
    n: int n
):<!wrt> I32 = "mac#anth_m_read_text"
fun k_close(fd: int):<!wrt> void = "mac#anth_m_close"
fun k_getaffinity{s:nat | s < 8}(s: int s):<!wrt> int = "mac#anth_m_getaffinity"
fun k_getcpu():<!ref> int = "mac#anth_m_getcpu"
fun k_clk_tck():<!ref> Long = "mac#anth_m_clk_tck"
fun k_l2_bytes():<!ref> Long = "mac#anth_m_l2_bytes"

(* sysconf by the name of what is asked: below 0 when the system does not know. *)
macdef _SC_PHYS_PAGES = $extval(int, "_SC_PHYS_PAGES")
macdef _SC_PAGESIZE = $extval(int, "_SC_PAGESIZE")

fun os_sysconf(name: int):<!ref> Long = "mac#sysconf"

(* ---- Memory ---- *)

macdef PROT_NONE = $extval(uint, "PROT_NONE")
macdef MAP_PRIVATE = $extval(uint, "MAP_PRIVATE")
(* Of no file, and not counted against the memory there is until it is used (linux/mman.h). *)
macdef MAP_ANONYMOUS = $extval(uint, "MAP_ANONYMOUS")
macdef MAP_NORESERVE = $extval(uint, "MAP_NORESERVE")
macdef MAP_FAILED = $extval(ptr, "MAP_FAILED")

fun os_mmap(
    wanted: ptr,
    bytes: llint,
    allowed: uint,
    flags: uint,
    fd: int,
    offset: lint
):<!wrt> ptr = "mac#mmap"

(* What a range is told by madvise (linux/mman.h). *)
abst@ype MemoryAdvice = $extype "int"

macdef MADV_HUGEPAGE = $extval(MemoryAdvice, "MADV_HUGEPAGE")
macdef MADV_NOHUGEPAGE = $extval(MemoryAdvice, "MADV_NOHUGEPAGE")
macdef MADV_POPULATE_WRITE = $extval(MemoryAdvice, "MADV_POPULATE_WRITE")

fun os_madvise(start: ptr, bytes: llint, advice: MemoryAdvice):<!wrt> int = "mac#madvise"
(* The address offset bytes after start: the prelude's own addition, whose size_t C makes of the long. *)
fun address_after{o:nat}(start: ptr, offset: llint(o)):<> ptr = "mac#atspre_add_ptr_bsz"
