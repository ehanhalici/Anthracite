%{#
#include "os_posix/base/process.cats"
%}

staload "foundation/doc_pixel.sats"

(* The monotonic clock in nanoseconds: CLOCK_MONOTONIC never reads below 0 and a C long is 64
   bits, so the count is a natural number at most I64_MAX (approved C boundary, 2026-12-19). *)
fun os_clock_ns():<!ref> [v:nat | v <= I64_MAX] llint(v) = "mac#anth_now_ns"
fun os_pause_microseconds(us: int):<!wrt> int = "mac#usleep"
fun os_getenv(k: string):<!ref> Stropt0 = "mac#getenv"
