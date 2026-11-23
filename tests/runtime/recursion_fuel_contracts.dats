(* Compile the same private scanner and visibility helper used in production
   (counted scans: the remaining-byte count is their termination metric);
   including the whole query implementation would pull unused Doc dependencies. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
#include "search/private/ix_query/skip_whitespace.hats"
#include "data_ast/folding/private/fold_region/mark_hidden_lines.hats"

fun ordinary_scans(): int = let
  val data = bufn_make{1}(1)
  val () = bufn_set(data, 0, CHAR_SPACE)
  val finish = skip_ws(data, 1, 0)
  val () = bufn_free(data)
  val hidden = bufn_make{1}(1)
  val done = mark_hidden_lines(hidden, 0, 1)
  val marked = bufn_get(hidden, 0)
  val () = bufn_free(hidden)
in if done andalso ieq(finish, 1) andalso ieq(marked, 1) then 0 else 1 end

implement main0() = let val code = ordinary_scans() in if code = 0 then () else exit(code) end
