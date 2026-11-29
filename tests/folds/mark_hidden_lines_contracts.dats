(* White-box test of the folding module's private visibility helper (counted
   walk over the hidden-line table). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
#include "data_ast/folding/private/fold_region/mark_hidden_lines.hats"

fun ordinary_marks(): int = let
    val hidden = bufn_make{1}(1)
    val done = mark_hidden_lines(hidden, 0, 1)
    val marked = bufn_get(hidden, 0)
    val () = bufn_free(hidden)
in
    if done andalso ieq(marked, 1) then 0 else 1
end

implement main0() = let
    val code = ordinary_marks()
in
    if code = 0 then () else exit(code)
end
