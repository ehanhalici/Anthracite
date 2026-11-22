#include "data_font/text/span/font_span_internal.hats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "data_font/native/text/native_text_items_work.sats"
(* Invariant: every analysis cluster/item ends strictly past its start (analysis is built from text, not font data). *)
fun partition_failed(): void = anth_die_void()
typedef PartitionPrevious = @{started=bool,candidate=FontSpanCandidate}
fun cut(previous: PartitionPrevious,next: FontSpanCandidate): int =
  if previous.started andalso font_span_candidate_same(previous.candidate,next) then 0 else 1
(* left counts the items still to cover; each cluster or item ends strictly past
   its start, so a step that does not advance is a broken analysis. *)
fun clusters{k:nat} .<k>. (left: int(k),f: !Font,assets: !NativeTextAssets,a: !NativeTextAnalysis,
  cuts: !Buf,start: int,limit: int,previous: PartitionPrevious): void =
  if left = 0 then () else let
    val finish=font_span_cluster_finish(a,start,limit)
    val item=native_text_item_read(a,start,finish) val face=font_span_candidate(f,assets,a,item)
    val ()=buf_set(cuts,start,cut(previous,face))
  in if ile(finish,start) then partition_failed() else let val step=airlock_pos(isub(finish,start)) in
    if step < left then clusters(left-step,f,assets,a,cuts,finish,limit,@{started=true,candidate=face}) else () end end
fun items{k:nat} .<k>. (left: int(k),f: !Font,assets: !NativeTextAssets,a: !NativeTextAnalysis,
  cuts: !Buf,start: int): void =
  if left = 0 then () else let
    val finish=native_text_item_finish(a,start)
    val initial: PartitionPrevious= @{started=false,candidate=SpanMissingCandidate()}
    val ()=clusters(airlock_nat(imax(0,isub(finish,start))),f,assets,a,cuts,start,finish,initial)
  in if ile(finish,start) then partition_failed() else let val step=airlock_pos(isub(finish,start)) in
    if step < left then items(left-step,f,assets,a,cuts,finish) else () end end
implement font_span_partition_mark(f,assets,a,cuts) =
  items(airlock_nat(imax(0,native_text_analysis_count(a))),f,assets,a,cuts,0)
