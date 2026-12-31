%{#
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <linux/mman.h>
#include <linux/perf_event.h>

/* The C library's headers tell of these only past POSIX; the declarations alone, checked by c_bindings.py. */
extern int madvise(void *, size_t, int);
extern int sched_getcpu(void);
extern long syscall(long, ...);

/* A counter as counters_linux.dats asks for it. In C because three of the fields are bits of a word, which
 * ATS has no name for. (machine_linux.dats takes this face in twice: by its own name and by machine_c.sats.) */
#ifndef ANTH_LINUX_COUNTER_ASKED
#define ANTH_LINUX_COUNTER_ASKED
/* What ioctl is asked with: glibc has another type for it than musl and bionic. */
#ifdef __GLIBC__
typedef unsigned long anth_ioctl_request;
#else
typedef int anth_ioctl_request;
#endif
static inline void anth_counter_asked(struct perf_event_attr *asked, unsigned long long event) {
  *asked = (struct perf_event_attr){.size = sizeof *asked, .type = PERF_TYPE_HARDWARE, .config = event, .disabled = 1, .exclude_kernel = 1, .exclude_hv = 1};
}
#endif
%}

(* What the runtime kernel's part of the backend asks of Linux, as it answers: the *_linux.dats of this
   directory read each answer once. Of machine_linux.dats, only the blocks that turn each answer into a typed
   one name it. *)
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

(* A C long, whatever it holds. *)
typedef Long = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)

(* sysconf by the name of what is asked: below 0 when the system does not know. *)
macdef _SC_CLK_TCK = $extval(int, "_SC_CLK_TCK")
macdef _SC_PHYS_PAGES = $extval(int, "_SC_PHYS_PAGES")
macdef _SC_PAGESIZE = $extval(int, "_SC_PAGESIZE")
(* _SC_LEVEL2_CACHE_SIZE, as the GNU C library numbers it: the name is its own. Another library does not
   know the number, and says so. *)
macdef SC_LEVEL2_CACHE_SIZE = 191

fun os_sysconf(name: int):<!ref> Long = "mac#sysconf"

(* ---- Files ---- *)

macdef O_RDONLY = $extval(uint, "O_RDONLY")
macdef O_CLOEXEC = $extval(uint, "O_CLOEXEC")

(* Where the name of a file is, and room for n bytes of what it holds: the cells of machine_c.sats. *)
abst@ype PathRoom = $extype "const char *"
abst@ype ReadRoom(n:int) = $extype "void *"

fun os_open_path(path: PathRoom, flags: uint):<!wrt> int = "mac#open"
fun os_close(fd: int):<!wrt> int = "mac#close"
(* The next bytes of an open file, at most count of them: 0 at its end, below 0 when they cannot be read. *)
fun os_read_text{r,n:nat | n <= r}(
    fd: int,
    room: ReadRoom(r),
    count: size_t(n)
):<!wrt> ssize_t = "mac#read"

(* ---- Processors ---- *)

(* The processor the calling thread is on, below 0 when the system does not tell. *)
fun os_getcpu():<!ref> int = "mac#sched_getcpu"

(* A bit for each of 1024 processors: the C library's own type for it is not in every one, so the two calls
   that take a mask are made by number. A number is a type of its own, which only its own call takes. *)
abst@ype CpuMask = $extype "void *"

macdef CPU_MASK_BYTES = 128UL

abst@ype GetAffinityNumber = $extype "long"
abst@ype SetAffinityNumber = $extype "long"

macdef SYS_sched_getaffinity = $extval(GetAffinityNumber, "SYS_sched_getaffinity")
macdef SYS_sched_setaffinity = $extval(SetAffinityNumber, "SYS_sched_setaffinity")

(* Of the calling thread (thread is 0). The first answers how many bytes of the mask it wrote, both below 0
   when they fail; what it did not write stays as it was. *)
fun os_sched_getaffinity(
    number: GetAffinityNumber,
    thread: int,
    bytes: ulint,
    mask: CpuMask
):<!wrt> lint = "mac#syscall"
fun os_sched_setaffinity(
    number: SetAffinityNumber,
    thread: int,
    bytes: ulint,
    mask: CpuMask
):<!wrt> lint = "mac#syscall"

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

(* ---- Counters (linux/perf_event.h) ---- *)

(* What a counter counts, and what is asked of one. *)
abst@ype HardwareEvent = $extype "unsigned long long"
abst@ype CounterRequest = $extype "anth_ioctl_request"

macdef PERF_COUNT_HW_CPU_CYCLES = $extval(HardwareEvent, "PERF_COUNT_HW_CPU_CYCLES")
macdef PERF_COUNT_HW_INSTRUCTIONS = $extval(HardwareEvent, "PERF_COUNT_HW_INSTRUCTIONS")
macdef PERF_COUNT_HW_CACHE_MISSES = $extval(HardwareEvent, "PERF_COUNT_HW_CACHE_MISSES")
macdef PERF_EVENT_IOC_ENABLE = $extval(CounterRequest, "PERF_EVENT_IOC_ENABLE")
macdef PERF_EVENT_IOC_DISABLE = $extval(CounterRequest, "PERF_EVENT_IOC_DISABLE")

abst@ype CounterAsked = $extype "struct perf_event_attr"
abst@ype PerfEventNumber = $extype "long"

macdef SYS_perf_event_open = $extval(PerfEventNumber, "SYS_perf_event_open")

(* All of it: a counter of that event for a thread's own code, that stands still when it is opened. *)
fun os_counter_asked(
    asked: &CounterAsked? >> CounterAsked,
    event: HardwareEvent
):<!wrt> void = "mac#anth_counter_asked"
(* A descriptor, or below 0. No C library wraps the call. *)
fun os_perf_event_open(
    number: PerfEventNumber,
    asked: &CounterAsked,
    thread: int,
    processor: int,
    group: int,
    flags: ulint
):<!wrt> lint = "mac#syscall"
fun os_counter_request(fd: int, request: CounterRequest, argument: int):<!wrt> int = "mac#ioctl"
(* The bytes of the count, 8 of them when it could be read. *)
fun os_read_count(fd: int, count: &Long >> _, bytes: size_t):<!ref> ssize_t = "mac#read"
