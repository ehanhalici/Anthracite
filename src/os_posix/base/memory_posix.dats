(* os/memory.sats: what POSIX has of it. How a range is reserved, and the hints, are in
   os_linux/base/memory_linux.dats: the flags of an anonymous mapping are no part of POSIX. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/memory.sats"
staload "os_posix/base/process_c.sats"
#include "foundation/checked_ix.hats"

implement memory_commit(range, offset, bytes) = let
    val start = address_after(range.start, offset)
in
    if int_word(os_mprotect(start, bytes, g0uint_lor(PROT_READ, PROT_WRITE))) = 0 then
        MemoryGiven()
    else
        MemoryRefused()
end

implement memory_release(range) = let
    (* no error: the range is one the system gave *)
    val _ = os_munmap(range.start, range.bytes)
in
end
