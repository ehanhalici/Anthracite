#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "search/literal/literal_search.sats"

(* Must be rejected (l <= 4096): the limit of a search is one it can hold. *)
fn rejected_limit(pattern: !LiteralPattern, source: !Buf, ranges: &Buf >> _): Nat =
    (literal_collect(pattern, source, ranges, 4097)).count
