#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES = 256

staload "airlock.sats"
staload "mem.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/visual/visual_layout.sats"
(* mask[i, i + left) = v; the entry proves i + left <= capacity (bufn_reserve
   states it as a static index, a no-op while the mask covers the document). *)
fun span_fill{c,n,i:nat | i + n <= c} .<n>. (left: int(n),mask: !BufN(c),i: int(i),v: int): void =
  if left = 0 then () else let val ()=bufn_set(mask,i,v) in span_fill(left-1,mask,i+1,v) end
fun span_fill_in{c:nat}(mask: &BufN(c) >> BufN(c2),lo: int,hi: int,v: int): #[c2:nat] void = let
  val a=airlock_nat(lo) val b=airlock_nat(hi)
  val ()=bufn_reserve(mask,b)
in if a > b then () else span_fill(b - a,mask,a,v) end
fun mask_fill(mask: &Buf >> _,lo: int,hi: int,v: int): void = let
  val ()=buf_index_var(mask)
  val ()=span_fill_in(mask,lo,hi,v)
in buf_unindex_var(mask) end
(* The list marker of an item: KMark directly under KLi. *)
fun list_mark_item{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): int = let
  val p_idx = doc_node_parent(d, i)
in
  if is_kind(doc_node_kind(d, i), KMark) andalso ige(p_idx, 0) andalso is_kind(doc_node_kind(d, p_idx), KLi) then p_idx else ~1
end
fun in_ordered_list{nD1,tD1:nat}(d: !DocOf(nD1, tD1), li: int): bool = let
  val list = doc_node_parent(d, li)
in ige(list, 0) andalso is_kind(doc_node_kind(d, list), KOl) end

(* "- " of a bullet item without a task box: read mode draws it as "• ". *)
fun is_bullet_mark{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = let
  val li = list_mark_item(d, i)
in
  ige(li, 0) andalso not(in_ordered_list(d, li)) andalso ilt(doc_find_child(d, li, KTask), 0)
end
(* "12. " of an ordered item: read mode keeps the number as written. *)
fun is_ordered_mark{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = let
  val li = list_mark_item(d, i)
in ige(li, 0) andalso in_ordered_list(d, li) end

fun is_table_pipe_mark{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = let
  val k = doc_node_kind(d, i)
  val p_idx = doc_node_parent(d, i)
  val p_k = if ige(p_idx, 0) then doc_node_kind(d, p_idx) else KNone
in
  is_kind(k, KMark) andalso is_kind(p_k, KTableRow)
end

fun hidden_markup{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = let
  val k = doc_node_kind(d, i)
  val p_idx = doc_node_parent(d, i)
  val p_k = if ige(p_idx, 0) then doc_node_kind(d, p_idx) else KNone
  val h_mark = is_kind(k, KMark) andalso not(is_bullet_mark(d, i)) andalso not(is_ordered_mark(d, i)) andalso not(is_table_pipe_mark(d, i))
in
  h_mark orelse is_kind(k, KLinkDest) orelse is_kind(k, KLinkTitle)
  orelse is_kind(k, KTableDelim) orelse is_kind(p_k, KMathb)
  orelse ine(anth_iand(doc_node_flags(d, i), FL_READ_HIDDEN), 0)
end

fun apply_callout_prefix_mask{nD1,tD1:nat}(d: !DocOf(nD1, tD1), mask: &Buf >> _, i: int, st: int): void = let
  val p_idx = doc_node_parent(d, i)
in
  if ige(p_idx, 0) andalso is_kind(doc_node_kind(d, p_idx), KCallout) andalso ige(st, 0) then let
    val ls = doc_line_start(d, doc_line_of(d, st))
  in
    if ige(ls, 0) andalso igt(st, ls) then mask_fill(mask, ls, st, 0) else ()
  end else ()
end

fun apply_preview_node_mask{nD1,tD1:nat}(d: !DocOf(nD1, tD1), mask: &Buf >> _, i: int, st: int, en: int): void = let
  val k = doc_node_kind(d, i)
  val () = apply_callout_prefix_mask(d, mask, i, st)
in
  if hidden_markup(d, i) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill(mask, st, en, 0)
  else if is_bullet_mark(d, i) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill(mask, st, iadd(st, 1), 2)
  else if is_kind(k, KEscape) andalso ige(st, 0) andalso ilt(st, en) then
    mask_fill(mask, st, iadd(st, 1), 0)
  else if is_kind(k, KQuote) andalso ige(st, 0) then let
    val cs = doc_node_cstart(d, i)
  in
    if igt(cs, st) then mask_fill(mask, st, cs, 0) else ()
  end else ()
end

fun apply_node_mask{nD1,tD1:nat}(d: !DocOf(nD1, tD1), key: VisualKey, mask: &Buf >> _, i: int): void = let
  val st = doc_node_start(d, i)
  val en = doc_node_end(d, i)
  val line = doc_line_of(d, st)
  val l_hid = doc_is_line_hidden(d, line)
  val is_raw = ige(line, key.rawStart) andalso ile(line, key.rawFinish)
in
  if ieq(l_hid, 1) orelse is_on(doc_node_hidden(d, i)) then
    (if ige(st, 0) andalso ilt(st, en) then mask_fill(mask, st, en, 0) else ())
  else if not(is_raw) then
    apply_preview_node_mask(d, mask, i, st, en)
  else ()
end

fun nodes{nD1,tD1:nat}{n:nat} .<n>. (left: int(n), d: !DocOf(nD1, tD1), key: VisualKey, mask: &Buf >> _, i: int): void =
  if left = 0 then () else let
    val () = apply_node_mask(d, key, mask, i)
  in
    nodes(left - 1, d, key, mask, iadd(i, 1))
  end

(* U+2022 as UTF-8 at text[a, a + 3). *)
fun emit_bullet{c,a:nat | a + 3 <= c}(text: !BufN(c), at: int(a)): int(a + 3) = let
  val () = bufn_set(text, at, 226)
  val () = bufn_set(text, at + 1, 128)
  val () = bufn_set(text, at + 2, 162)
in
  at + 3
end

(* Position i of n: mask[i] and map word i are inside by i + left <= n, the
   output offset a <= 3i keeps text[a, a + 3) inside 3n. *)
fun project{nD1,tD1:nat}{cm,ct,cp,k,i,a:nat | i + k <= cm; 3*(i + k) <= ct; 4*(i + k) + 4 <= cp; a <= 3*i} .<k>. (
  left: int(k), d: !DocOf(nD1, tD1), mask: !BufN(cm), text: !BufN(ct), map: !BufN(cp), i: int(i), at: int(a)
): [r:nat | r <= 3*(i + k)] int(r) =
  if left = 0 then let val () = bufn_set32(map, i, at) in at end else let
    val () = bufn_set32(map, i, at)
    val m = bufn_get(mask, i)
    val byte = doc_peek(d, i)
  in
    if ieq(m, 2) then project(left - 1, d, mask, text, map, i + 1, emit_bullet(text, at))
    else if ine(m, 0) orelse ieq(byte, 10) then let
      val () = bufn_set(text, at, byte)
    in project(left - 1, d, mask, text, map, i + 1, at + 1) end
    else project(left - 1, d, mask, text, map, i + 1, at)
  end

(* Mask, text and map are sized for n bytes where they are made; bufn_reserve
   restates the three capacities as static indices (no-ops then). *)
fun project_all{nD1,tD1:nat}{cm,ct,cp:nat}(d: !DocOf(nD1, tD1), mask: &BufN(cm) >> BufN(cm2), text: &BufN(ct) >> BufN(ct2), map: &BufN(cp) >> BufN(cp2), n: int): #[cm2,ct2,cp2:nat] int = let
  val nn = airlock_nat(n)
  val () = bufn_reserve(mask, nn)
  val () = bufn_reserve(text, 3 * nn)
  val () = bufn_reserve(map, 4 * nn + 4)
in project(nn, d, mask, text, map, 0, 0) end

fun project_buffers{nD1,tD1:nat}(d: !DocOf(nD1, tD1), mask: &Buf >> _, text: &Buf >> _, map: &Buf >> _, n: int): int = let
  val () = buf_index_var(mask)
  val () = buf_index_var(text)
  val () = buf_index_var(map)
  val length = project_all(d, mask, text, map, n)
  val () = buf_unindex_var(map)
  val () = buf_unindex_var(text)
  val () = buf_unindex_var(mask)
in length end

(* A document past this size gets an empty projection: the byte counts below stay inside int. *)
macdef VISUAL_PROJECTION_MAX_BYTES = 268435454
implement visual_projection_make(d, key) =
  let val n = if igt(doc_len(d), VISUAL_PROJECTION_MAX_BYTES) then 0 else doc_len(d)
    var mask = buf_make(imax(1, n)) val () = buf_zero(mask)
    val () = mask_fill(mask, 0, n, 1)
    val () = nodes(airlock_nat(doc_nnodes(d)), d, key, mask, 0)
    var text = buf_make(imax(1, imul(n, 3))) var map = buf_make(imul(iadd(n, 1), 4))
    val length = project_buffers(d, mask, text, map, n) val () = buf_free(mask) val fitted = buf_set_len_checked(text, length)
    val () = if fitted then () else println!("event=buf_length status=failed reason=length_outside_capacity")
    (* nlines+1 row offsets, then the pending-line count (visual_rows_pending). *)
    val words=iadd(doc_nlines(d),2)
    var lines=buf_make(imul(words,WORD32_BYTES)) val ()=buf_zero(lines) val ()=buf_extend(lines,airlock_nat(imul(words,WORD32_BYTES)))
  in VisualRows(text,map,lines,buf_make(VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES),0,key,visual_plans_make(VISUAL_ROW_PLAN_CACHE_ENTRIES,doc_nlines(d))) end
