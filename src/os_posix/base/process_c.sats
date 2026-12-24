%{#
#include "os_posix/base/process.cats"
#include <sys/mman.h>
%}

staload "foundation/doc_pixel.sats"

(* The monotonic clock in nanoseconds: CLOCK_MONOTONIC never reads below 0 and a C long is 64
   bits, so the count is a natural number at most I64_MAX (approved C boundary, 2026-12-19). *)
fun os_clock_ns():<!ref> [v:nat | v <= I64_MAX] llint(v) = "mac#anth_now_ns"
fun os_pause_microseconds(us: int):<!wrt> int = "mac#usleep"
fun os_getenv(k: string):<!ref> Stropt0 = "mac#getenv"

(* ---- Memory (sys/mman.h) ---- *)

(* What may be done with the bytes of a mapping. *)
macdef PROT_READ = $extval(uint, "PROT_READ")
macdef PROT_WRITE = $extval(uint, "PROT_WRITE")

(* Both answer 0 when it is done. *)
fun os_mprotect(start: ptr, bytes: llint, allowed: uint):<!wrt> int = "mac#mprotect"
fun os_munmap(start: ptr, bytes: llint):<!wrt> int = "mac#munmap"
(* The address offset bytes after start: the prelude's own addition, whose size_t C makes of the long. *)
fun address_after{o:nat}(start: ptr, offset: llint(o)):<> ptr = "mac#atspre_add_ptr_bsz"
