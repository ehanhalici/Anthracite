%{#
#include <fcntl.h>
#include <sys/mman.h>
#ifdef __ANDROID__
/* The headers have it for Android 11 and later alone; the C library linked in has it. */
extern int memfd_create(const char *, unsigned);
#endif
%}

(* Memory shared with the compositor, by the calls of POSIX: win_wl/wl_shared_memory.dats alone imports
   this face. *)
staload "os_posix/descriptor.sats"
staload "win_wl/wl_shared_memory.sats"

(* How the object is opened (fcntl.h). *)
macdef O_RDWR = $extval(uint, "O_RDWR")
macdef O_CREAT = $extval(uint, "O_CREAT")
macdef O_EXCL = $extval(uint, "O_EXCL")

#if defined(ANTHRACITE_ANDROID)
#then
(* The C library of Android has no shm_open: an object without a name in the system. The right to the descriptor comes
   with one, and only then. *)
fun os_memfd_create(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | name: string,
    flags: uint
):<!wrt> #[d:int] int(d) = "mac#memfd_create"
#else
(* A new object under a name of the system; the right to the descriptor comes with one, and only then. *)
fun os_shm_open(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | name: string,
    flags: uint,
    mode: uint
):<!wrt> #[d:int] int(d) = "mac#shm_open"
(* The name goes; the object stays for as long as something has it open or mapped. *)
fun os_shm_unlink(name: string):<!wrt> int = "mac#shm_unlink"

#endif

(* The object at d has n bytes: what is mapped lies within it, and nothing cuts it short. *)
absview ObjectBytes(d:int,n:int)

(* The object has n bytes from now on, all 0 and all there: a write into them does not fail for want of
   room. 0, or the number of the error. *)
fun os_posix_fallocate{d:nat}{n:pos}(
    pf: !FdHeld(d), has: !unit_v >> option_v(ObjectBytes(d, n), r == 0) | fd: int(d),
    at: lint(0),
    n: lint(n)
):<!wrt> #[r:int] int(r) = "mac#posix_fallocate"

(* The w words of a mapping of 4 * w bytes, and what munmap takes back with them. *)
viewdef Mapped(l:addr,w:int) = (array_v(uint, l, w), MappingHeld(l, w))

macdef PROT_READ = $extval(uint, "PROT_READ")
macdef PROT_WRITE = $extval(uint, "PROT_WRITE")
macdef MAP_SHARED = $extval(int, "MAP_SHARED")

(* The address mmap answers when it failed: not the null pointer, so it has a name of its own. *)
stacst map_failed:addr

macdef MAP_FAILED = $extval(ptr(map_failed), "MAP_FAILED")

(* The first bytes of the object, shared: at is the_null_ptr, where the system chooses. *)
fun os_mmap{d:nat}{w:pos}{n:int | 4 * w <= n}(
    has: ObjectBytes(d, n), pf: !FdHeld(d) | at: ptr(null),
    bytes: size_t(4 * w),
    protection: uint,
    flags: int,
    fd: int(d),
    from: lint(0)
):<!wrt> [l:addr] (option_v(Mapped(l, w), l != map_failed) | ptr(l)) = "mac#mmap"
fun os_munmap{l:addr}{w:pos}(
    pf: Mapped(l, w) | at: ptr(l),
    bytes: size_t(4 * w)
):<!wrt> int = "mac#munmap"
