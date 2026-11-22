#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/unicode/unicode_sort.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_pairs.sats"

fun composable(row: NormalizationRow): bool =
  normalization_is_canonical(row.kind) andalso ieq(row.count,2) andalso not(row.excluded)

fun pair_count {n:nat} .<n>. (n: int(n), draft: !NormalizationDraft, i: int, total: int): int =
  if n = 0 then total else let
    val next = iadd(total,if composable(normalization_draft_row(draft,i)) then 1 else 0)
  in pair_count(n-1,draft,iadd(i,1),next) end

implement normalization_draft_pair_count(draft) =
  pair_count(airlock_nat(normalization_draft_count(draft)),draft,0,0)

(* invariant: output sized from the counted pairs of the same draft *)
fun pair_overflow(): void = anth_die_void()

(* The output holds count pairs of three words, fixed when it is allocated; each
   emitted pair is one record, checked once against count. *)
fun emit_pair{c,cnt,t:nat | 12*cnt <= c}(
  draft: !NormalizationDraft, output: !BufN(c), cnt: int(cnt), row: NormalizationRow, t: int(t)
): void = if t < cnt then let
  val () = bufn_set32(output,3*t,normalization_draft_mapping(draft,row.offset))
  val () = bufn_set32(output,3*t+1,normalization_draft_mapping(draft,iadd(row.offset,1)))
in bufn_set32(output,3*t+2,row.cp) end else pair_overflow()

fun emit{c,cnt,n,i,t:nat | 12*cnt <= c; i <= n} .<n-i>. (
  n: int(n), draft: !NormalizationDraft, output: !BufN(c), cnt: int(cnt), i: int(i), t: int(t)
): void = if i >= n then () else let
  val row = normalization_draft_row(draft,i)
in if composable(row) then let
    val () = emit_pair(draft,output,cnt,row,t)
  in emit(n,draft,output,cnt,i+1,t+1) end
  else emit(n,draft,output,cnt,i+1,t) end

implement normalization_draft_pairs(draft) = let
  val count = airlock_nat(normalization_draft_pair_count(draft))
  val output = bufn_make(12*count+4)
  val () = emit(airlock_nat(normalization_draft_count(draft)),draft,output,count,0,0)
  val sorted = buf_index_close(output)
  val () = unicode_rows_sort(sorted,count,3,1)
  val () = unicode_rows_sort(sorted,count,3,0)
  val () = buf_set_len(sorted,12*count)
in sorted end
