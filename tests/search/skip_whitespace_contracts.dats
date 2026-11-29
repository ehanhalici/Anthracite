(* White-box test of the search module's private scanner (counted scan: the
   remaining-byte count is its termination metric). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
#include "search/private/ix_query/skip_whitespace.hats"

fun ordinary_scan(): int = let
    val data = bufn_make{1}(1)
    val () = bufn_set(data, 0, CHAR_SPACE)
    val finish = skip_ws(data, 1, 0)
    val () = bufn_free(data)
in
    if ieq(finish, 1) then 0 else 1
end

implement main0() = let
    val code = ordinary_scan()
in
    if code = 0 then () else exit(code)
end
